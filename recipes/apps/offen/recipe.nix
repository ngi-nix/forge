{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.offen;
  usageSnippets = forge-lib.snippets.usage app;

  # The default operator password (in containers, in the NixOS VM and in tests).
  operatorPassword = app.services.components.offen.secrets.operator-password.value;

  # Offen is served by the reverse proxy.
  offenUrl = "https://localhost:${toString app.services.reverseProxy.endpoint.forwardedPort}";
in
{
  apps.offen = {
    displayName = "Offen";
    description = "Fair and privacy-focused web analytics.";
    categories = with forge-lib.categories; [ Analytics ];
    longDescription = ''
      Offen is a self-hosted web analytics server that gives operators insight
      into usage while allowing users to access, review, and delete their own
      data.
    '';
    usage = ''
      First, launch the app [in a container](app/${app.name}#run-container) or
      [in a NixOS VM](app/${app.name}#run-nixos).

      Offen needs HTTPS to encrypt data in the browser.
      ${usageSnippets.self-signed-certificate}

      #### Operator

      Open the [login page](${offenUrl}/login/) and log in as the default
      operator, created on the first start:

      - Email: `${app.parameters.operatorEmail}`
      - Password: `${operatorPassword}`

      After login, the auditorium view provides operator account statistics,
      such as page views, visitors, referrers and top pages.

      Use **Console** (`/console/`) to change operator password and email,
      create more accounts, and share accounts with other operators (invitations
      are sent by email, which needs SMTP configuration).

      #### Website integration

      To collect statistics of a website, copy the **Embed code** of the account
      from its auditorium, and add it to the HTML of each page of the website:

      ```html
      <script async src="${offenUrl}/script.js" data-account-id="<account-id>"></script>
      ```

      Offen shows a consent banner to each visitor of the website, and collects
      data only after the visitor opts in.

      #### Website visitors

      Visitors can open the [user auditorium](${offenUrl}/auditorium/) in the
      same browser, to review the data which Offen collected about them, change
      their consent, or delete their data.
    '';

    icon = ./icon.svg;

    links = {
      website = "https://www.offen.dev";
      docs = "https://docs.offen.dev";
      source = "https://github.com/offen/offen";
    };

    ngi.grants = {
      Review = [
        "offen"
        "OffenOne"
      ];
    };

    parameters = {
      port = {
        value = 3000;
        description = "Internal port of the Offen web server, served by the reverse proxy.";
      };
      operatorAccount = {
        value = "Offen";
        description = "Name of the default operator account, created on the first start.";
      };
      operatorEmail = {
        value = "admin@localhost";
        description = "Email address of the default operator, used for login.";
      };
    };

    services = {
      components.offen = {
        process = {
          command = pkgs.offen;
          argv = [ "serve" ];

          environment = {
            OFFEN_SERVER_PORT = app.parameters.port;
            OFFEN_DATABASE_DIALECT = "sqlite3";
            OFFEN_DATABASE_CONNECTIONSTRING = "/var/lib/offen/offen.db";
            # Requests come from the reverse proxy, so disable rate limiting by IP address.
            OFFEN_SERVER_REVERSEPROXY = lib.boolToString app.services.reverseProxy.enable;
          };

          # Create the default operator account on the first start
          # (`offen setup` refuses to overwrite existing data).
          # `offen setup` creates the database before it validates the password,
          # hence remove the database after a failure, to run the setup again on the next start.
          # Password is passed with `-password`, because `offen setup` otherwise reads
          # it only from a terminal. It is visible in process list while setup runs,
          # on first start only.
          preStart = ''
            if [ ! -e "$OFFEN_DATABASE_CONNECTIONSTRING" ]; then
              offen setup \
                -name ${lib.escapeShellArg app.parameters.operatorAccount} \
                -email ${lib.escapeShellArg app.parameters.operatorEmail} \
                -password "$(< "$CREDENTIALS_DIRECTORY"/operator-password)" \
                || { rm -f "$OFFEN_DATABASE_CONNECTIONSTRING"; exit 1; }
            fi
          '';

          packages = [
            pkgs.coreutils # `rm` in `preStart`
            pkgs.offen
          ];
        };

        secrets.secret = {
          value = "aW5zZWN1cmUtZGVmYXVsdA=="; # "insecure-default"
          description = "Base64 encoded secret for signing login cookies.";
          environment = "OFFEN_SECRET";
          # Offen expects 16 random bytes, base64 encoded.
          generator = "${pkgs.openssl}/bin/openssl rand -base64 16";
        };

        secrets.operator-password = {
          value = "default-password";
          description = "Password of the default operator (at least 8 characters).";
        };

        endpoints = {
          web = {
            port = app.parameters.port;
            proxy.path = "/";
          };
        };

        healthcheck = {
          enable = true;
          test = [
            "curl"
            "-fs"
            "http://offen:${toString app.parameters.port}/healthz"
          ];
          packages = [ pkgs.curl ];
          interval = "3s";
          timeout = "3s";
          startPeriod = "10s";
          retries = 10;
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.offen = {
            packages = [
              pkgs.bash # required for entering the container
              pkgs.coreutils # required for mkdir
              pkgs.offen # required for admin tasks
            ];
          };
        };

        nixos = {
          enable = true;
          packages = [
            pkgs.offen # required for admin tasks
          ];
        };
      };
    };

    test.services = {
      packages = [ pkgs.curl ];
      script = ''
        # Through the reverse proxy, with a self-signed certificate
        curl="curl --insecure --retry 5 --retry-max-time 120 --retry-all-errors"

        $curl https://localhost | grep "Offen Fair Web Analytics"

        # Log in as the default operator
        $curl --fail --request POST https://localhost/api/login \
          --header "Content-Type: application/json" \
          --data ${
            lib.escapeShellArg (
              builtins.toJSON {
                username = app.parameters.operatorEmail;
                password = operatorPassword;
              }
            )
          }
      '';
    };
  };
}
