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

      The service runs a cluster of one node (`--single-node`), which makes the layout of the cluster automatically.
      In the configuration form of the service, you can change the environment variables, the fields of `garage.toml`, and the options of `garage server`.
      For example, this makes an S3 API key and a bucket at the start of the service:

      ```
      podman run --rm \
        -e GARAGE_DEFAULT_ACCESS_KEY=GKmykey123 \
        -e GARAGE_DEFAULT_SECRET_KEY=my-secret-key-1234 \
        -e GARAGE_DEFAULT_BUCKET=my-bucket \
        localhost/garage:latest \
        --default-bucket
      ```

      Run the container with `--forge-help` to see all flags.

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

    parameters = {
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
                  # Only for tests and demonstrations. Use `openssl rand -hex 32`
                  # to make a secret for a real cluster.
                  rpc_secret = "1799bccfd7411eddcf9ebd316bc1f5287ad12a68094e1c6ac6abde7e6feae1ec";
                  s3_api.api_bind_addr = "[::]:${toString app.parameters.s3ApiPort}";
                  admin.api_bind_addr = "[::]:${toString app.parameters.adminApiPort}";
                };
              }
            ];
            settings."garage.toml" = [ "settings" ];
          };
          environment = {
            RUST_LOG = {
              description = "Log filter of the service, for example `garage=debug`.";
              default = "netapp=info,garage=info";
            };
            GARAGE_LOG_FORMAT = {
              description = "Format of the service logs.";
              enum = [
                "text"
                "json"
              ];
              default = "text";
            };
            GARAGE_DEFAULT_ACCESS_KEY = {
              description = "ID of the default S3 API key (`defaultAccessKey`), with at least 8 characters.";
            };
            GARAGE_DEFAULT_SECRET_KEY = {
              description = "Secret of the default S3 API key (`defaultAccessKey`), with at least 16 characters.";
            };
            GARAGE_DEFAULT_BUCKET = {
              description = "Name of the default bucket (`defaultBucket`).";
            };
          };
          references = {
            commandLine = "https://garagehq.deuxfleurs.fr/documentation/reference-manual/configuration/";
            configFile = "https://garagehq.deuxfleurs.fr/documentation/reference-manual/configuration/";
            environment = "https://garagehq.deuxfleurs.fr/documentation/reference-manual/configuration/";
          };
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
        EXEC="podman exec garage_garage_1"
      else
        EXEC=""
      fi

      # `--single-node` makes the layout of the cluster.
      for i in $(seq 1 30); do
        if $EXEC garage -c ${configFile} bucket create test-bucket; then break; fi
        sleep 1
      done
      $EXEC garage -c ${configFile} bucket list | grep test-bucket
    '';

    test.services.containerScript = ''
      help=$(podman run --rm --network none localhost/garage:latest --forge-help)
      grep --fixed-strings -- "--single-node" <<<"$help"
      grep --fixed-strings -- "--db-engine <value>" <<<"$help"
      # The labels of the image also show the flags.
      podman image inspect --format '{{ index .Labels "usage" }}' localhost/garage:latest |
        grep --fixed-strings -- "--db-engine <value>"
      podman container runlabel help localhost/garage:latest |
        grep --fixed-strings -- "--db-engine <value>"
      status=0
      podman run --rm --network none localhost/garage:latest --single-node=maybe || status=$?
      test "$status" = 64

      podman run --detach --name configured --network none \
        --env GARAGE_LOG_FORMAT=json \
        --env GARAGE_DEFAULT_ACCESS_KEY=GKforgetest \
        --env GARAGE_DEFAULT_SECRET_KEY=forge-test-secret-key \
        --env GARAGE_DEFAULT_BUCKET=forge-bucket \
        localhost/garage:latest \
        --default-bucket \
        --db-engine sqlite \
        --s3-api.s3-region forge-region \
        --forge-set 'garage.toml:block_size=2097152'
      for i in $(seq 1 30); do
        if podman exec configured garage -c ${configFile} bucket list 2>/dev/null | grep forge-bucket; then break; fi
        sleep 1
      done
      logs=$(podman logs configured 2>&1)
      grep --fixed-strings "Config: garage.toml: set db_engine in /" <<<"$logs"
      grep --fixed-strings "Config: garage.toml: set s3_api.s3_region in /" <<<"$logs"
      grep --fixed-strings "Config: garage.toml: set block_size in /" <<<"$logs"
      grep "Running: .*/garage server --default-bucket --single-node" <<<"$logs"
      grep --ignore-case "sqlite" <<<"$logs"
      # JSON logs.
      grep '^{.*"level"' <<<"$logs"
      podman exec configured garage -c ${configFile} bucket list | grep forge-bucket
      podman exec configured garage -c ${configFile} key list | grep GKforgetest
      podman rm --force configured
    '';
  };
}
