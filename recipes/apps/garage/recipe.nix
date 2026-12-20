{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.garage;
  configFile = pkgs.replaceVars ./garage.toml {
    inherit (app.parameters) rpcPort s3ApiPort adminApiPort;
  };

  # The default values of the secrets (in containers, in the NixOS VM and in tests).
  inherit (app.services.components.garage) secrets;
  rpcSecret = secrets.rpc-secret.value;
  accessKey = secrets.default-access-key.value;
  secretKey = secrets.default-secret-key.value;

  # Only for the usage and the test, because the value can change at run time.
  defaultBucket = app.parameterValues.GARAGE_DEFAULT_BUCKET;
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
      Use the `-c` flag to specify a different path:

      ```
      garage -c /path/to/garage.toml status
      ```

      The `garage` command connects to the server with the RPC secret, which by
      default is set to `${rpcSecret}`:

      ```
      export GARAGE_RPC_SECRET=${rpcSecret}
      ```

      #### Default bucket

      By default, Garage runs as a single node and makes the
      `${defaultBucket}` bucket and an S3 API key for it. The ID of the key is
      `${accessKey}` and its secret is `${secretKey}`. NixOS deployments
      generate both. The region is `garage`:

      ```
      curl --aws-sigv4 aws:amz:garage:s3 --user ${accessKey}:${secretKey} \
        -T file.txt http://localhost:${toString app.parameters.s3ApiPort}/${defaultBucket}/file.txt
      ```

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
      singleNode = {
        value = true;
        description = "Run as a single node with a default bucket and a default S3 API key.";
      };
      GARAGE_DEFAULT_BUCKET = {
        value = "garage";
        description = "Name of the default bucket (with `singleNode`).";
        environment = true;
      };
      RUST_LOG = {
        value = "netapp=info,garage=info";
        description = "Log filter of the service, for example `garage=debug`.";
        environment = true;
      };
    };

    services = {
      components.garage = {
        process.preStart = ''
          mkdir -p /var/lib/garage/meta /var/lib/garage/data
        '';
        process.command = pkgs.garage;
        process.argv = [
          "-c"
          "${configFile}"
          "server"
        ]
        ++ lib.optionals app.parameters.singleNode [
          "--single-node"
          # Also makes the default key.
          "--default-bucket"
        ];
        secrets.rpc-secret = {
          value = "1799bccfd7411eddcf9ebd316bc1f5287ad12a68094e1c6ac6abde7e6feae1ec";
          description = "Secret shared by the nodes of the cluster, 32 bytes hex encoded.";
          environment = "GARAGE_RPC_SECRET";
        };
        secrets.default-access-key = {
          value = "GK0123456789abcdef01234567";
          description = "ID of the default S3 API key (with `singleNode`), `GK` and 12 bytes hex encoded.";
          environment = "GARAGE_DEFAULT_ACCESS_KEY";
          generator = "printf 'GK%s' \"$(${pkgs.openssl}/bin/openssl rand -hex 12)\"";
        };
        secrets.default-secret-key = {
          value = "f7a1c23ce7ca1e7cd2b4b8d4ad0fce4e2b1e9e1d6f4c3b2a1908f7e6d5c4b3a2";
          description = "Secret of the default S3 API key (with `singleNode`), 32 bytes hex encoded.";
          environment = "GARAGE_DEFAULT_SECRET_KEY";
        };
        process.references.environment = "https://garagehq.deuxfleurs.fr/documentation/reference-manual/configuration/";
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

      # Use the default key to write to the default bucket and to read from it.
      S3="http://localhost:${toString app.parameters.s3ApiPort}/${defaultBucket}/hello.txt"
      echo "hello garage" > /tmp/hello.txt
      curl -s -f --aws-sigv4 aws:amz:garage:s3 --user ${accessKey}:${secretKey} -T /tmp/hello.txt "$S3"
      curl -s -f --aws-sigv4 aws:amz:garage:s3 --user ${accessKey}:${secretKey} "$S3" | grep "hello garage"

      $EXEC garage -c ${configFile} bucket create test-bucket
      $EXEC garage -c ${configFile} bucket list | grep test-bucket

      # Change a parameter without a rebuild (only NixOS has this file).
      parameters=/etc/forge/garage/parameters.env
      if [ -f "$parameters" ]; then
        grep "^# GARAGE_DEFAULT_BUCKET=${defaultBucket}$" "$parameters"
        echo "GARAGE_DEFAULT_BUCKET=other-bucket" >> "$parameters"
        systemctl restart garage
        curl -s -f --retry 10 --retry-max-time 120 --retry-all-errors http://localhost:${toString app.parameters.adminApiPort}/metrics > /dev/null
        $EXEC garage -c ${configFile} bucket list | grep other-bucket
      fi
    '';
  };
}
