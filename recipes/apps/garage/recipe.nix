{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.garage;
  configFile = app.services.components.garage.process.configData."garage.toml".source;

  # The configuration file is in `$XDG_CONFIG_HOME` at run time. Thus, the
  # command line cannot contain its path.
  garageServer = pkgs.writeShellScriptBin "garage" ''
    export GARAGE_CONFIG_FILE="''${GARAGE_CONFIG_FILE:-$XDG_CONFIG_HOME/garage.toml}"
    exec ${lib.getExe pkgs.garage} "$@"
  '';

  # The default value of the RPC secret (in containers, in the NixOS VM and in tests).
  rpcSecret = app.services.components.garage.secrets.rpc-secret.value;
in
{
  pkgs.garage = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.garage_2;
    };
  };
  apps.garage = {
    displayName = "Garage";
    description = "Lightweight geo-distributed data store compatible with Amazon S3.";
    categories = with forge-lib.categories; [ Development ];
    usage = ''
      Garage is a self-hostable S3-compatible object storage service designed for
      geo-distributed clusters on commodity hardware.

      #### Configuration

      Garage reads its configuration from `/etc/garage.toml` by default.
      Use the `-c` flag or the `GARAGE_CONFIG_FILE` environment variable to specify a different path:

      ```
      garage -c /path/to/garage.toml status
      ```

      The `garage` command connects to the server with the RPC secret, which by
      default is set to `${rpcSecret}`:

      ```
      export GARAGE_RPC_SECRET=${rpcSecret}
      ```

      The container runs `garage server --single-node`, a cluster of one node that makes the layout of the cluster automatically.
      The arguments of the container replace `server --single-node`.
      To replace `garage.toml`, mount a file at `/config/garage.toml`.
      In the configuration form of the service, you can change the environment variables, the fields of `garage.toml`, and the command line, for example the flags of `garage server`.
      For example, this makes an S3 API key and a bucket at the start of the service:

      ```
      podman run --rm \
        -e GARAGE_DEFAULT_ACCESS_KEY=GKmykey123 \
        -e GARAGE_DEFAULT_SECRET_KEY=my-secret-key-1234 \
        -e GARAGE_DEFAULT_BUCKET=my-bucket \
        localhost/garage:latest \
        server --single-node --default-bucket
      ```

      Run the container with `server --help` to see the flags of `garage server`.

      #### Example

      Check cluster node status

      ```
      garage status
      ```

      Create a storage bucket

      ```
      garage bucket create my-bucket
      ```

      List all buckets

      ```
      garage bucket list
      ```

      Create an API access key

      ```
      garage key create my-app-key
      ```

      Grant a key read and write access to a bucket

      ```
      garage bucket allow --read --write --owner my-bucket --key my-app-key
      ```
    '';

    links = {
      website = "https://garagehq.deuxfleurs.fr";
      docs = "https://garagehq.deuxfleurs.fr/documentation/quick-start/";
      source = "https://git.deuxfleurs.fr/Deuxfleurs/garage";
    };

    ngi.grants = {
      Entrust = [
        "Garage"
      ];
      Commons = [
        "Garage-AdminUI"
        "Garage-Performance"
      ];
    };

    icon = ./icon.svg;

    programs = {
      packages = [
        pkgs.garage
      ];

      runtimes.shell.enable = true;
    };

    parameters = (lib.importJSON ./garage.env.json) // {
      rpcPort = {
        value = 3900;
        description = "Port of the Garage RPC, for the nodes of the cluster.";
      };
      s3ApiPort = {
        value = 3901;
        description = "Port of the Garage S3 API.";
      };
      adminApiPort = {
        value = 3902;
        description = "Port of the Garage admin API.";
      };
    };

    services = {
      components.garage = {
        process = {
          usageSpec = lib.importJSON ./garage.usage.json // {
            # The `flatten` of structopt replaces the `about` of the program
            # with the documentation of `Secrets`.
            about = "S3-compatible object store for self-hosted geo-distributed deployments";
          };
          preStart = ''
            mkdir -p /var/lib/garage/meta /var/lib/garage/data
          '';
          commandModule.modules = [
            ./_upstream/commands/garage.nix
            {
              package = garageServer;
              singleNode = true;
            }
          ];
          configModule = {
            inputs = import ./_upstream/config-files.nix;
            modules = [
              {
                settings = {
                  metadata_dir = "/var/lib/garage/meta";
                  data_dir = "/var/lib/garage/data";
                  replication_factor = 1;
                  rpc_bind_addr = "[::]:${toString app.parameters.rpcPort}";
                  s3_api.api_bind_addr = "[::]:${toString app.parameters.s3ApiPort}";
                  admin.api_bind_addr = "[::]:${toString app.parameters.adminApiPort}";
                };
              }
            ];
            settings."garage.toml" = [ "settings" ];
            schemas."garage.toml" = lib.importJSON ./garage.toml.schema.json;
          };
          references = {
            commandLine = "https://garagehq.deuxfleurs.fr/documentation/reference-manual/configuration/";
            configFile = "https://garagehq.deuxfleurs.fr/documentation/reference-manual/configuration/";
            environment = "https://garagehq.deuxfleurs.fr/documentation/reference-manual/configuration/";
          };
        };
        secrets.rpc-secret = {
          value = "1799bccfd7411eddcf9ebd316bc1f5287ad12a68094e1c6ac6abde7e6feae1ec";
          description = "Secret shared by the nodes of the cluster, 32 bytes hex encoded.";
          environment = "GARAGE_RPC_SECRET";
        };
        endpoints = {
          rpc = {
            port = app.parameters.rpcPort;
            appProtocol = "garage-rpc";
          };
          s3-api = {
            port = app.parameters.s3ApiPort;
          };
          admin-api = {
            port = app.parameters.adminApiPort;
          };
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.garage.packages = [
            pkgs.bash
            pkgs.coreutils
            pkgs.garage
          ];
        };

        nixos = {
          enable = true;
          packages = [
            pkgs.garage
          ];
        };
      };
    };

    test.services.script = ''
      curl -s -f --retry 10 --retry-max-time 120 --retry-all-errors http://localhost:${toString app.parameters.adminApiPort}/metrics > /dev/null

      if command -v podman >/dev/null 2>&1; then
        EXEC="podman exec -e GARAGE_RPC_SECRET=${rpcSecret} garage_garage_1"
      else
        EXEC="env GARAGE_RPC_SECRET=${rpcSecret}"
      fi

      # `--single-node` makes the layout of the cluster.
      for i in $(seq 1 30); do
        if $EXEC garage -c ${configFile} bucket create test-bucket; then break; fi
        sleep 1
      done
      $EXEC garage -c ${configFile} bucket list | grep test-bucket
    '';

    test.services.containerScript = ''
      # The labels of the image show the command line of the service.
      podman image inspect --format '{{ index .Labels "usage" }}' localhost/garage:latest |
        grep --fixed-strings -- "--default-bucket"
      podman image inspect --format '{{ index .Labels "ngi-forge.usage" }}' localhost/garage:latest |
        grep --fixed-strings -- '"bin":"garage"'
      podman container runlabel help localhost/garage:latest |
        grep --fixed-strings -- "--single-node"

      # A changed `garage.toml` replaces the file of the image.
      config=$(mktemp --directory)
      podman run --rm --network none --entrypoint cat localhost/garage:latest ${configFile} |
        grep --invert-match '^db_engine\|^block_size' > "$config/settings.toml"
      { printf 'db_engine = "sqlite"\nblock_size = 2097152\n'; cat "$config/settings.toml"; } > "$config/garage.toml"
      chmod a+r "$config/garage.toml"

      podman run --detach --name configured --network none \
        --env GARAGE_LOG_FORMAT=json \
        --env GARAGE_DEFAULT_ACCESS_KEY=GKforgetest \
        --env GARAGE_DEFAULT_SECRET_KEY=forge-test-secret-key \
        --env GARAGE_DEFAULT_BUCKET=forge-bucket \
        --env GARAGE_METRICS_TOKEN=forge-metrics-token \
        --volume "$config/garage.toml:/config/garage.toml:ro" \
        localhost/garage:latest \
        server --single-node --default-bucket
      for i in $(seq 1 30); do
        if podman exec -e GARAGE_RPC_SECRET=${rpcSecret} configured garage -c ${configFile} bucket list 2>/dev/null | grep forge-bucket; then break; fi
        sleep 1
      done
      logs=$(podman logs configured 2>&1)
      grep "Running: .*/garage server --single-node --default-bucket$" <<<"$logs"
      # `db_engine` of the mounted file.
      podman exec -e GARAGE_RPC_SECRET=${rpcSecret} configured test -e /var/lib/garage/meta/db.sqlite
      # JSON logs.
      grep '^{.*"level"' <<<"$logs"
      podman exec -e GARAGE_RPC_SECRET=${rpcSecret} configured garage -c ${configFile} bucket list | grep forge-bucket
      podman exec -e GARAGE_RPC_SECRET=${rpcSecret} configured garage -c ${configFile} key list | grep GKforgetest
      # `GARAGE_METRICS_TOKEN` gives the token of `/metrics`.
      metrics() {
        podman exec -e GARAGE_RPC_SECRET=${rpcSecret} configured bash -c 'exec 3<>/dev/tcp/127.0.0.1/${toString app.parameters.adminApiPort}
          printf "GET /metrics HTTP/1.0\r\nAuthorization: Bearer %s\r\n\r\n" "$1" >&3
          head -n 1 <&3' _ "$1"
      }
      metrics forge-metrics-token | grep " 200 "
      metrics other-token | grep --invert-match " 200 "
      podman rm --force configured
    '';
  };
}
