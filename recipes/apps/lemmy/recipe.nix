{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.lemmy;
in
{
  pkgs.lemmy = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.lemmy-server;
    };
  };

  apps.lemmy = {
    displayName = "Lemmy";
    description = "🐀 A decentralised discussion platform for communities.";
    categories = with forge-lib.categories; [
      Feed
      News
    ];
    longDescription = ''
      Lemmy is a self-hostable link aggregator and discussion platform for
      the fediverse. It is federated using ActivityPub, allowing users on one
      instance to subscribe to communities, post links and discussions, and
      vote and comment across other federated instances.
    '';
    usage = ''
      First, launch the app [in a container](app/${app.name}#run-container) or
      [in a NixOS VM](app/${app.name}#run-nixos).

      ##### Web Interface and API

      Open the [web interface and API](http://localhost:${toString app.services.components.lemmy.endpoints.web.forwardedPort})
      in your browser or federated client.

      The backend API is accessible at:

      ```bash
      curl http://localhost:${toString app.services.components.lemmy.endpoints.web.forwardedPort}/api/v3/site
      ```
    '';

    links = {
      website = "https://join-lemmy.org";
      docs = "https://join-lemmy.org/docs";
      source = "https://github.com/LemmyNet/lemmy";
    };

    ngi.grants = {
      Core = [
        "Lemmy-Scale"
      ];
      Entrust = [
        "Lemmy-PrivateCommunities"
      ];
      Review = [
        "Lemmy"
        "LemmyFed-AP"
      ];
    };

    icon = ./icon.svg;

    parameters = {
      port = {
        value = 8536;
        description = "Port of the Lemmy web interface and API.";
      };
    };

    services = {
      components.lemmy = {
        process = {
          configData."config.hjson" = {
            source = pkgs.replaceVars ./config.hjson {
              inherit (app.parameters) port;
            };
            path = "config.hjson";
          };

          command = pkgs.writeShellScriptBin "lemmy_server" ''
            export LEMMY_CONFIG_LOCATION="''${LEMMY_CONFIG_LOCATION:-$XDG_CONFIG_HOME/config.hjson}"
            exec ${lib.getExe pkgs.lemmy} "$@"
          '';
        };

        healthcheck = {
          enable = true;
          test = [
            "${lib.getExe pkgs.curl}"
            "-fs"
            "http://localhost:${toString app.parameters.port}/api/v3/site"
          ];
          packages = [ pkgs.curl ];
          interval = "3s";
          timeout = "3s";
          startPeriod = "15s";
          retries = 20;
        };

        endpoints = {
          web = {
            port = app.parameters.port;
          };
        };
      };

      resources.database.nixosConfig = {
        services.postgresql = {
          enable = true;
          ensureDatabases = [ "lemmy" ];
          ensureUsers = [
            {
              name = "lemmy";
              ensureDBOwnership = true;
            }
          ];
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.lemmy = {
            packages = [
              pkgs.bash # required for entering the container
              pkgs.coreutils # required for basic utilities
              pkgs.curl
              pkgs.lemmy
            ];
          };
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
          packages = [
            pkgs.curl
            pkgs.lemmy
          ];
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
      packages = [ pkgs.curl ];
      script = ''
        curl="curl --retry 10 --retry-max-time 120 --retry-all-errors"

        $curl localhost:${toString app.parameters.port}/api/v3/site | grep "Lemmy"
      '';
    };
  };
}
