{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.omnom;
  stateDir = app.services.components.omnom.process.stateDir;
  port = toString app.parameters.port;
  usageSnippets = forge-lib.snippets.usage app;
  forwardedPort = toString app.services.components.omnom.endpoints.web.forwardedPort;
in
{
  pkgs.omnom = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.omnom;
    };
  };

  apps.omnom = {
    displayName = "Omnom";
    description = "Webpage bookmarking, snapshotting, and feed aggregation service.";
    longDescription = ''
      Omnom is a self-hosted web content preservation and bookmarking service.
      It saves webpage snapshots as rendered by your browser, aggregates
      RSS/Atom feeds, supports multi-user collections and ActivityPub
      federation, and offers full-text search across saved content.
    '';

    categories = with forge-lib.categories; [
      Archiving
      Feed
    ];

    icon = ./icon.svg;

    usage = ''
      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      Then open
      [http://localhost:${forwardedPort}](http://localhost:${forwardedPort})
      in your browser to access Omnom.

      To sign in as the configured user (`${app.parameters.user}`) when running
      locally in a container or NixOS test environment, visit:

      [http://localhost:${forwardedPort}/login?token=${app.services.components.omnom.secrets.login-token.value}](http://localhost:${forwardedPort}/login?token=${app.services.components.omnom.secrets.login-token.value})

      On full NixOS deployments, a random `login-token` secret is generated
      at deployment time, or additional users can be registered when SMTP is
      configured.

      ${usageSnippets.see-docs}
    '';

    links = {
      docs = "https://github.com/asciimoo/omnom/wiki";
      source = "https://github.com/asciimoo/omnom";
      website = "https://omnom.zone/";
    };

    ngi.grants = {
      Core = [
        "Omnom-ActivityPub"
      ];
      Review = [
        "Omnom"
      ];
    };

    parameters = {
      port = {
        value = 7331;
        description = "Port of the Omnom web interface.";
      };
      user = {
        value = "omnom";
        description = "Username of the initial Omnom account.";
      };
      email = {
        value = "omnom@localhost";
        description = "Email address of the initial Omnom account.";
      };
    };

    services = {
      components.omnom = {
        process = {
          command = pkgs.omnom;
          argv = [
            "listen"
            "--config"
            "$XDG_CONFIG_HOME/config.yml"
          ];
          configData."config.yml" = {
            source = ./config.yml;
            path = "config.yml";
            parameters = [ "port" ];
          };
          environment = {
            SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
          };
          packages = with pkgs; [
            coreutils
            omnom
          ];
          preStart = ''
            mkdir -p ${stateDir}/data
            if [ ! -e ${stateDir}/db.sqlite3 ]; then
              {
                omnom --config "$XDG_CONFIG_HOME/config.yml" create-user \
                  ${lib.escapeShellArg app.parameters.user} \
                  ${lib.escapeShellArg app.parameters.email}
                omnom --config "$XDG_CONFIG_HOME/config.yml" set-token \
                  ${lib.escapeShellArg app.parameters.user} \
                  login \
                  "$(< "$CREDENTIALS_DIRECTORY/login-token")"
              } || {
                rm -f ${stateDir}/db.sqlite3
                exit 1
              }
            fi
          '';
        };
        secrets.login-token = {
          value = "omnom-login-token";
          description = "Initial passwordless login token for the configured Omnom account.";
        };
        endpoints = {
          web = {
            port = app.parameters.port;
          };
        };
      };

      runtimes.container.enable = true;
      runtimes.nixos.enable = true;
    };

    test.services.script = ''
      curl="curl --retry 10 --retry-max-time 60 --retry-all-errors"
      $curl -fsS "http://localhost:${port}/" -o index.html
      grep -qi "omnom" index.html
      $curl -fsS "http://localhost:${port}/docs/" -o docs.html
      grep -qi "omnom" docs.html

      $curl -fsS -L -c cookies.txt -b cookies.txt \
        "http://localhost:${port}/login?token=${app.services.components.omnom.secrets.login-token.value}" \
        -o logged-in.html
      grep -qi ${lib.escapeShellArg app.parameters.user} logged-in.html
    '';
  };
}
