{
  forge-lib,
  lib,
  pkgs,
  config,
  ...
}:
let
  app = config.apps.beacondb;
  usageSnippets = forge-lib.snippets.usage app;
in
{
  apps.beacondb = {
    displayName = "BeaconDB";
    description = "A privacy focused assisted GPS service written in Rust.";
    categories = with forge-lib.categories; [
      Network
    ];
    usage = ''
      This is a privacy focused assisted GPS service written in Rust.

      #### Getting Started
      beacondb requires a PostgreSQL database. There are several ways to run the server:
        - **Container:** Run beacondb together with a PostgreSQL service using the container runtime.
        - **NixOS/VM:** Run beacondb as a NixOS service with PostgreSQL configured by the VM runtime.
        - **Local binary:** Use the beacondb binary directly with an existing PostgreSQL instance.

      For instructions on starting each runtime, click the `Run` button in the top-right corner of this page.

      If you already have PostgreSQL running locally, you can start beacondb directly with:

      ```bash
      beacondb -c ${app.data.config.name} serve
      ```

      Example config.toml:

      ```
      ${app.data.config}
      ```

      In the container or the NixOS VM, the geolocation API is available at
      `https://localhost:${toString app.services.reverseProxy.endpoint.forwardedPort}/v1/geolocate`.
      beacondb reads the client address from the `X-Forwarded-For` header of the
      reverse proxy. ${usageSnippets.self-signed-certificate}
    '';

    icon = ./icon.svg;

    data = {
      config = ./config.toml;
    };

    links = {
      website = "https://beacondb.net";
      docs = "https://github.com/beacondb/beacondb#readme";
      source = "https://github.com/beacondb/beacondb";
    };

    ngi.grants = {
      Commons = [
        "BeaconDB"
      ];
    };

    programs = {
      mainPackage = pkgs.beacondb;
      packages = [ pkgs.beacondb ];
      runtimes.program.enable = true;
      runtimes.shell.enable = true;
    };

    parameters = {
      port = {
        value = 8080;
        description = "Internal port of the beacondb geolocation API, served by the reverse proxy.";
      };
    };

    services = {
      components.beacondb = {
        process = {
          configData."config.toml" = {
            # Connect to the `database` resource over TCP/IP, which works in
            # containers too (the example `config.toml` uses a UNIX socket).
            text = ''
              database_url = "postgres://postgres@database/postgres"
              http_port = ${toString app.parameters.port}
              h3_resolution = 8

              [stats]
              path = "stats.json"
              archived_reports = 0
            '';
            path = "config.toml";
          };

          command = pkgs.beacondb;

          argv = [
            "-c"
            "$XDG_CONFIG_HOME/config.toml"
            "serve"
          ];
        };

        endpoints.web = {
          port = app.parameters.port;
          proxy.path = "/";
        };
      };

      resources.database.nixosConfig = {
        services.postgresql.enable = true;
      };

      runtimes = {
        container = {
          enable = true;
          resources.database.nixosConfig = {
            services.postgresql.enableTCPIP = true;
            services.postgresql.authentication = ''
              host all all 0.0.0.0/0 trust
              host all all ::0/0 trust
            '';
          };
        };
        nixos = {
          enable = true;
          nixosConfig = {
            services.postgresql.authentication = ''
              local all all trust
              host all all 127.0.0.1/32 trust
              host all all ::1/128 trust
            '';
          };
        };
      };
    };

    test.programs.script = ''
      beacondb --help | grep "Serve the beacondb"
    '';

    test.services = {
      packages = [ pkgs.curl ];
      script = ''
        # beacondb serves after it connects to the database and migrates it.
        # Request through the reverse proxy (self-signed certificate), which sets
        # the `X-Forwarded-For` header. Without any data, no location is found.
        response=$(curl --insecure --retry 10 --retry-max-time 120 --retry-all-errors -s \
          --header "Content-Type: application/json" --data '{}' \
          https://localhost/v1/geolocate)
        echo "$response"
        echo "$response" | grep notFound
      '';
    };
  };
}
