{
  forge-lib,
  lib,
  config,
  pkgs,
  ...
}:
let
  app = config.apps.ties;
in
{
  apps.ties = {
    displayName = "Ties";
    description = "A federated network to bookmark, organize, share and discover good web pages.";
    categories = with forge-lib.categories; [ Uncategorised ];
    usage = ''
      Ties is a personal and federated space for keeping track of the web pages you care about. Use it to build collections of interesting pages, browse and search bookmarks, share curated lists with others, and discover pages through people whose taste you trust.

      Ties is designed around the idea that finding good websites is valuable and that sharing carefully curated collections can help others discover them. You can follow other users, explore their collections, and build a network of trusted users whose bookmarks become part of your search and discovery space.

      #### Getting Started
      Ties requires a PostgreSQL database. There are several ways to run the server:

      - **Container:** Run Ties together with a PostgreSQL service using the container runtime.
      - **NixOS/VM:** Run Ties as a NixOS service with PostgreSQL configured by the VM runtime.
      - **Local binary:** Use the Ties binary directly with an existing PostgreSQL instance.

      For instructions on starting each runtime, click the `Run` button in the top-right corner of this page.

      If you already have PostgreSQL running locally, you can start Ties directly with:

      ```bash
      ties start \ 
        --database-url <pg-socket> \ 
        --base-url http://localhost:${toString app.parameters.port} \ 
        --listen localhost:${toString app.parameters.port}
      ```

      Once Ties is running, open the web interface:

      [http://localhost:${toString app.services.components.ties.endpoints.web.forwardedPort}](http://localhost:${toString app.services.components.ties.endpoints.web.forwardedPort})

      Optionally setup the administrator credentials for this instance:

      - **Username:** `configData.adminUsername` (defaults to `admin`)
      - **Password:** `configData.adminPasswordFile` path to a file with the admin password (defaults to `/var/lib/ties/admin-password`, password defaults to `Admin@1234`)

      #### Discovery

      Ties provides several ways to discover new web pages:

      - Browse collections shared by other users.
      - Follow users whose interests and taste you enjoy.
      - Search through bookmarks from users you trust.
      - Expand your search to include users trusted by people you already trust.

      You can also annotate, highlight, and discuss web pages with other users.

      #### Sharing

      Collections can be shared with other Ties users or exposed publicly on the web. This makes Ties useful both as a personal bookmark manager and as a way to curate and publish reading lists or collections of interesting websites.

      #### Browser Compatibility

      When running a self-hosted instance locally, some browsers may not work correctly with the default configuration. Ties uses secure cookies for authentication, but browsers differ in whether they allow secure cookies when accessing an application over `http://localhost`.

      If you are unable to log in, try accessing the instance with a browser that supports secure cookies on `localhost` eg. Chromium.

      #### Current Limitations

      Ties is currently in an exploratory alpha stage, so features and behavior may change between releases.

      Only single-user instances are currently supported. The project also recommends treating all data as publicly available, including bookmarks in private lists.

      For more information, see the [Ties documentation](${app.links.docs}).
    '';

    links = {
      website = "https://demo.ties.pub";
      source = "https://github.com/raffomania/ties";
      docs = "https://github.com/raffomania/ties/blob/main/doc/index.md";
    };

    icon = ./icon.svg;

    ngi.grants = {
      Commons = [
        "Ties"
      ];
    };

    programs = {
      mainPackage = pkgs.ties;
      packages = [ pkgs.ties ];
      runtimes.program.enable = true;
      runtimes.shell.enable = true;
    };

    parameters = {
      port = {
        value = 8080;
        description = "Port of the Ties web interface.";
      };
    };

    services = {
      components.ties = {
        process = {
          configData."adminUsername" = {
            text = "admin";
            path = "adminUsername";
          };
          configData."adminPasswordFile" = {
            text = "/var/lib/ties/admin-password";
            path = "adminPasswordFile";
          };

          command = pkgs.writeShellScriptBin "ties" ''
            export ADMIN_USERNAME=$(<"$XDG_CONFIG_HOME/adminUsername")
            export ADMIN_PASSWORD="Admin@1234"

            ADMIN_PASS_FILE=$(<"$XDG_CONFIG_HOME/adminPasswordFile")
            if [ -s "$ADMIN_PASS_FILE" ]; then
              export ADMIN_PASSWORD=$(<"$ADMIN_PASS_FILE")
            fi

            exec ${lib.getExe pkgs.ties} "$@"
          '';

          environment = lib.mkMerge [
            (lib.importJSON ./ties.env.json)
            { TIES_BASE_URL.default = "http://localhost:${toString app.parameters.port}"; }
          ];
          argv = [
            "start"
            "--database-url"
            "postgresql://postgres@database/postgres"
            "--listen"
            "0.0.0.0:${toString app.parameters.port}" # accept connections from outside the container
          ];
        };
        endpoints = {
          web = {
            port = app.parameters.port;
          };
        };
      };

      resources.database.nixosConfig = {
        services.postgresql.enable = true;
      };

      runtimes.container = {
        enable = true;
        resources.database.nixosConfig = {
          services.postgresql.enableTCPIP = true;
          services.postgresql.authentication = ''
            host all all 0.0.0.0/0 trust
            host all all ::0/0 trust
          '';
        };
      };

      runtimes.nixos = {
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

    test.services.nixosConfig = {
      environment.variables = {
        TIES_BASE_URL = "http://ties.test";
        # A relative path, from `/tmp`, the working directory of the test script.
        FORGE_CONFIG_DIR = "../etc/forge-config";
      };
      environment.etc."forge-config/ties/adminUsername" = {
        text = "test_admin";
        mode = "0444";
      };
    };

    test.services.containerScript = ''
      logs=$(podman logs ties_ties_1 2>&1)
      grep --fixed-strings -- "--base-url http://ties.test" <<<"$logs"
      grep --fixed-strings -- "Config: adminUsername -> /config/adminUsername" <<<"$logs"
      podman inspect --format '{{ index .Config.Labels "ngi-forge.environment" }}' ties_ties_1 |
        grep --fixed-strings TIES_BASE_URL
      # The arguments replace `start ...`. Thus, `--help` without `start` shows no `--listen`.
      podman run --rm --network none localhost/ties:latest start --help | grep --fixed-strings -- --listen
    '';

    test.services.script = ''
      # wait for ties to become ready
      for i in $(seq 1 10); do
        if curl -fs "http://localhost:${toString app.parameters.port}"; then
          exit 0
        fi
        sleep 3
      done
      echo "Ties did not become ready in time"
      exit 1
    '';

  };
}
