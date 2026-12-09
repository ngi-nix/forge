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
  baseUrl = "http://localhost:${toString app.services.resources.reverse-proxy.endpoints.web.forwardedPort}";
  backendPort = 8535;
  uiPort = 1234;
in
{
  pkgs.lemmy = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.lemmy-server;
    };
  };

  pkgs.lemmy-ui = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.lemmy-ui;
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

      ##### Web Interface

      Open [${baseUrl}](${baseUrl}) in your browser to access the Lemmy web
      interface (`lemmy-ui`), or connect any compatible Lemmy client to the same
      address.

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
        description = "Port of the Lemmy web interface and API.";
      };
    };

    services = {
      components = {
        lemmy = {
          process = {
            configData."config.hjson" = {
              source = pkgs.replaceVars ./config.hjson {
                port = backendPort;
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
              "http://localhost:${toString backendPort}/api/v3/site"
            ];
            packages = [ pkgs.curl ];
            interval = "3s";
            timeout = "3s";
            startPeriod = "15s";
            retries = 20;
          };
        };

        lemmy-ui = {
          dependsOn = [ "lemmy" ];

          process = {
            command = pkgs.writeShellScriptBin "lemmy-ui" ''
              cd ${pkgs.lemmy-ui}
              exec ${lib.getExe pkgs.nodejs-slim} ${pkgs.lemmy-ui}/dist/js/server.js "$@"
            '';

            environment = {
              LEMMY_UI_HOST = "0.0.0.0:${toString uiPort}";
              LEMMY_UI_LEMMY_INTERNAL_HOST = "lemmy:${toString backendPort}";
              LEMMY_UI_LEMMY_EXTERNAL_HOST = "localhost:${toString app.services.resources.reverse-proxy.endpoints.web.forwardedPort}";
              LEMMY_UI_HTTPS = "false";
              NODE_ENV = "production";
            };
          };

          healthcheck = {
            enable = true;
            test = [
              "${lib.getExe pkgs.curl}"
              "-fs"
              "http://localhost:${toString uiPort}"
            ];
            packages = [ pkgs.curl ];
            interval = "3s";
            timeout = "3s";
            startPeriod = "10s";
            retries = 20;
          };
        };
      };

      resources = {
        database.nixosConfig = {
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

        reverse-proxy = {
          role = "frontend";
          endpoints = {
            web = {
              port = app.parameters.port;
            };
          };
          nixosConfig = {
            services.nginx = {
              enable = true;
              upstreams = {
                lemmy_backend.servers."lemmy:${toString backendPort}" = { };
                lemmy_ui.servers."lemmy-ui:${toString uiPort}" = { };
              };
              commonHttpConfig = ''
                map "$request_method:$http_accept" $lemmy_proxpass {
                  default "http://lemmy_ui";
                  "~^(?:GET|HEAD):.*?application/(?:activity|ld)\+json" "http://lemmy_backend";
                  "~^(?!(?:GET|HEAD)).*:" "http://lemmy_backend";
                }
              '';
              virtualHosts."_" = {
                listen = [
                  {
                    addr = "0.0.0.0";
                    port = app.parameters.port;
                  }
                ];
                locations = {
                  "~ ^/(api|pictrs|feeds|nodeinfo|\\.well-known|sitemap\\.xml)" = {
                    proxyPass = "http://lemmy_backend";
                    proxyWebsockets = true;
                    recommendedProxySettings = true;
                  };
                  "= /.well-known/security.txt" = {
                    proxyPass = "http://lemmy_ui";
                    recommendedProxySettings = true;
                  };
                  "/" = {
                    recommendedProxySettings = true;
                    extraConfig = ''
                      absolute_redirect off;
                      rewrite ^(.+)/+$ $1 permanent;

                      proxy_pass $lemmy_proxpass;
                    '';
                  };
                };
              };
            };
          };
        };
      };

      runtimes = {
        container = {
          enable = true;
          components = {
            lemmy.packages = [
              pkgs.bash # required for entering the container
              pkgs.coreutils # required for basic utilities
              pkgs.curl
              pkgs.lemmy
            ];
            lemmy-ui.packages = [
              pkgs.bash # required for entering the container
              pkgs.coreutils # required for basic utilities
              pkgs.curl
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
      # Loading all four container images (PostgreSQL, Lemmy, Lemmy-UI, nginx)
      # exceeds the default 4 GiB disk in the container test VM.
      nixosConfig.virtualisation.diskSize = lib.mkForce 8192;
      script = ''
        curl="curl --retry 10 --retry-max-time 120 --retry-all-errors"
        port="${toString app.parameters.port}"

        $curl -fs "localhost:$port" | grep -qi "Lemmy"
        $curl -fs -o /dev/null "localhost:$port/static/${pkgs.lemmy-ui.version}/js/client.js"
        $curl -fs "localhost:$port/api/v3/site" | grep -q '"Lemmy"'
        $curl -fs "localhost:$port/nodeinfo/2.1" | grep -q '"lemmy"'
        $curl -fs -H "Accept: application/activity+json" "localhost:$port/" | grep -q "Application"
        $curl -fs -X POST \
          -H "Content-Type: application/json" \
          -d '{"username_or_email":"admin","password":"password"}' \
          "localhost:$port/api/v3/user/login" | grep -q '"jwt"'
      '';
    };
  };
}
