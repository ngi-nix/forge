{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.lemmy;
  usageSnippets = forge-lib.snippets.usage app;
  baseUrl = "http://localhost:${toString app.services.components.lemmy.endpoints.web.forwardedPort}";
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
      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      This recipe runs the `lemmy_server` backend (HTTP API, ActivityPub
      federation, NodeInfo, and RSS feeds) backed by PostgreSQL. It does not
      include the `lemmy-ui` web frontend, so you can connect any compatible
      Lemmy client to `${baseUrl}` or use the HTTP API directly.

      ##### Administration

      An initial administrator account is created on first start:

      - **Username:** `admin`
      - **Password:** `password`

      > [!CAUTION]
      > The default configuration stores these evaluation credentials in the
      > Nix store, which is world-readable, and disables TLS
      > (`tls_enabled: false`). Before deploying publicly, provide a custom
      > configuration via `LEMMY_CONFIG_LOCATION` and serve Lemmy behind an
      > HTTPS reverse proxy.

      ##### HTTP API

      Query instance and federation endpoints:

      ```bash
      # Instance metadata and configuration
      curl ${baseUrl}/api/v3/site

      # NodeInfo metadata
      curl ${baseUrl}/nodeinfo/2.1

      # ActivityPub site actor
      curl -H "Accept: application/activity+json" ${baseUrl}/
      ```

      Log in as the administrator, create a community, and publish a post
      (requires `jq`):

      ```bash
      JWT=$(curl -fs -X POST ${baseUrl}/api/v3/user/login \
        -H "Content-Type: application/json" \
        -d '{"username_or_email": "admin", "password": "password"}' \
        | jq -r .jwt)

      COMMUNITY_ID=$(curl -fs -X POST ${baseUrl}/api/v3/community \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $JWT" \
        -d '{"name": "general", "title": "General Discussion"}' \
        | jq -r .community_view.community.id)

      curl -fs -X POST ${baseUrl}/api/v3/post \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $JWT" \
        -d "{\"name\": \"Hello Lemmy\", \"community_id\": $COMMUNITY_ID, \"body\": \"First post!\"}"

      curl -fs ${baseUrl}/api/v3/post/list
      ```

      ##### RSS Feeds

      Fetch RSS feeds for all posts or a specific community:

      ```bash
      curl ${baseUrl}/feeds/all.xml
      curl ${baseUrl}/feeds/c/general.xml
      ```

      ##### Configuration

      You can change the exposed port using the `port` parameter (for example,
      `--set port=8537` with the `forge` CLI), or override `LEMMY_CONFIG_LOCATION`
      with your own `config.hjson` file.

      ${usageSnippets.see-docs}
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
        description = "Port of the Lemmy HTTP API.";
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
