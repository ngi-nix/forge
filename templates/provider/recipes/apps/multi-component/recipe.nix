{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.multi-component;
in
{
  apps.multi-component = {
    displayName = "Advanced Example";
    description = "Advanced multi-component configuration.";
    categories = with forge-lib.categories; [ Development ];
    usage = ''
      This application demonstrates the _hello-web_ package running across all
      Forge runtimes.

      ## Program

      Run _hello-web_ CLI in a _program_ or _shell_ runtime.

      CLI returns a default greeting:

      ```bash
      $ hello-web
      ```

      ```bash
      Hello, world!
      ```

      ## Service

      Run _hello-web_ and _PostgREST API_ as web service with _PostgreSQL_
      database and _Nginx _reverse proxy in a _container_ or _nixos_ runtime.

      ```
      ┌─────────────────────────────────────┐
      │ Resource: reverse-proxy (nginx:443) │
      └──────────────┬──────────────────────┘
                     │
             ┌───────┴────────┐
             ▼                ▼
      ┌─────────────┐  ┌─────────────┐
      │  Component  │  │  Component  │
      │  web (:5000)│  │  api (:5001)│
      └──────┬──────┘  └──────┬──────┘
             │                │
             └───────┬────────┘
                     ▼
      ┌─────────────────────────────────────┐
      │   Resource: database (postgres)     │
      └─────────────────────────────────────┘
      ```

      ### Web service

      The web service returns a random greeting in one of several languages:

      ```bash
      curl --insecure https://localhost:10443/
      ```

      ```bash
      Bonjour, monde!
      ```

      ### API

      The API service allows to read and write to the greetings database:

      -  List all greetings

      ```bash
      curl --insecure https://localhost:10443/api/greetings
      ```

      - Filter greetings by language

      ```bash
      curl --insecure "https://localhost:10443/api/greetings?language=eq.English"
      ```

      - Add a new greeting

      ```bash
      curl --insecure -X POST \
        --header "Content-Type: application/json" \
        --data '{"language":"Japanese","message":"こんにちは、世界！"}' \
        https://localhost:10443/api/greetings
      ```
    '';

    links = {
      website = "https://github.com/ngi-nix/forge";
    };

    ngi.grants = {
      Commons = [
        "Example 1"
        "Example 2"
      ];
      Core = [
        "Example 1"
        "Example 2"
      ];
    };

    # Parameters with `runtime = true`, used through `app.runtimeParameters` and
    # `configData.<file>.runtimeParameters`, can be changed when the services
    # start, without a rebuild, e.g.
    # `FORGE_PARAMETER_DB_NAME=greetings nix run .#apps.multi-component.container`.
    parameters = {
      dbEnable = {
        value = true;
        description = "Whether the web service stores the greetings in the database.";
        runtime = true;
      };
      dbName = {
        value = "postgres";
        description = "Name of the database with the greetings.";
        runtime = true;
      };
    };

    programs = {
      packages = [ pkgs.hello-web ];
      mainPackage = pkgs.hello-web;

      runtimes = {
        program.enable = true;
        shell.enable = true;
      };
    };

    services = {
      # Main web component
      components.web = {
        process = {
          command = pkgs.hello-web;
          argv = [ "serve" ];
          preStart = ''
            until pg_isready -h database -U postgres; do
              sleep 1
            done
            hello-web initdb
          '';
          packages = with pkgs; [
            coreutils
            hello-web
            postgresql
          ];
          environment = {
            DB_ENABLE = app.runtimeParameters.dbEnable;
            DB_HOST = "database";
            DB_NAME = app.runtimeParameters.dbName;
            DB_USER = "postgres";
          };
        };
        healthcheck = {
          enable = true;
          test = [
            "curl"
            "-fs"
            "http://localhost:5000/health"
          ];
          packages = [ pkgs.curl ];
          interval = "3s";
          timeout = "3s";
          startPeriod = "1s";
          retries = 10;
        };

        endpoints.web = {
          port = 5000;
          proxy.path = "/";
        };
      };

      # PostgREST API component
      components.api = {
        process = {
          configData."postgrest.conf" = {
            text = ''
              db-uri = "postgresql://postgres@database/@dbName@"
              db-schemas = "public"
              db-anon-role = "postgres"
              server-host = "0.0.0.0"
              server-port = 5001
            '';
            path = "postgrest.conf";
            runtimeParameters = [ "dbName" ];
          };
          command = pkgs.postgrest;
          argv = [ "$XDG_CONFIG_HOME/postgrest.conf" ];
          packages = with pkgs; [
            coreutils
            postgresql
          ];
        };
        healthcheck = {
          enable = true;
          test = [
            "curl"
            "-fs"
            "http://localhost:5001/"
          ];
          packages = [ pkgs.curl ];
          interval = "3s";
          timeout = "3s";
          startPeriod = "1s";
          retries = 10;
        };

        endpoints.api = {
          port = 5001;
          # Proxy `/api/greetings` to `/greetings`
          proxy.path = "/api/";
          proxy.stripPrefix = true;
        };

        # Wait for `web` which runs `initdb` to create the `greetings` table.
        dependsOn = [ "web" ];
      };

      # Resources (shared by web and api components)
      resources = {
        database.nixosConfig = {
          services.postgresql.enable = true;
        };
      };

      # Runtimes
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

    test.services = {
      script = ''
        # Through the reverse proxy, with a self-signed certificate
        curl="curl --insecure --retry 10 --retry-max-time 120 --retry-all-errors"
        $curl https://localhost/health | grep "OK"
        $curl "https://localhost/api/greetings?id=eq.1" | grep "Hello, world!"

        # Runtime parameter changed without a rebuild (NixOS runtime, which has
        # the parameters file).
        parameters=/etc/forge/multi-component/parameters.env
        if [ -f "$parameters" ]; then
          echo "FORGE_PARAMETER_DB_ENABLE=false" >> "$parameters"
          systemctl restart web
          journalctl -u web | grep "DB_ENABLE=false, skipping"
        fi
      '';
    };
  };
}
