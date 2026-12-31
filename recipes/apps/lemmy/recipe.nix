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
  baseUrl = app.services.reverseProxy.localUrl;
  backendPort = 8535;
  uiPort = 1234;

  reverseProxyConfig =
    { config, ... }:
    let
      inherit (config.forge.apps.lemmy.reverseProxy) domain;
      proxyHeaders = ''
        proxy_set_header Host $host$forge_lemmy_request_port;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-Host $host$forge_lemmy_request_port;
        proxy_set_header X-Forwarded-Server $hostname;
      '';
    in
    {
      services.nginx = {
        commonHttpConfig = ''
          map "$request_method:$http_accept" $lemmy_proxpass {
            default "http://lemmy-ui:${toString uiPort}";
            "~^(?:GET|HEAD):.*?application/(?:activity|ld)\+json" "http://lemmy:${toString backendPort}";
            "~^(?!(?:GET|HEAD)).*:" "http://lemmy:${toString backendPort}";
          }
        '';
        virtualHosts.${domain}.locations = {
          "~ ^/(pictrs|feeds|nodeinfo|\.well-known|sitemap\.xml)" = {
            proxyPass = "http://lemmy:${toString backendPort}";
            proxyWebsockets = true;
            recommendedProxySettings = false;
            extraConfig = proxyHeaders;
          };
          "= /.well-known/security.txt" = {
            proxyPass = "http://lemmy-ui:${toString uiPort}";
            recommendedProxySettings = false;
            extraConfig = proxyHeaders;
          };
          "/" = {
            proxyPass = lib.mkForce null;
            extraConfig = ''
              absolute_redirect off;
              rewrite ^(.+)/+$ $1 permanent;
              proxy_pass $lemmy_proxpass;
            '';
          };
        };
      };
    };
in
{
  pkgs.lemmy-server = {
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

      ${usageSnippets.self-signed-certificate}

      ##### Administration

      An initial administrator account is created on first start (with the
      default secret value when running locally):

      - **Username:** `admin`
      - **Password:** `insecure-default-password`

      ##### HTTP API

      Query instance and federation endpoints:

      ```bash
      # Instance metadata and configuration
      curl -k ${baseUrl}/api/v3/site

      # NodeInfo metadata
      curl -k ${baseUrl}/nodeinfo/2.1

      # ActivityPub site actor
      curl -k -H "Accept: application/activity+json" ${baseUrl}/
      ```

      Log in as the administrator, create a community, and publish a post
      (requires `jq`):

      ```bash
      JWT=$(curl -fsSk -X POST ${baseUrl}/api/v3/user/login \
        -H "Content-Type: application/json" \
        -d '{"username_or_email": "admin", "password": "insecure-default-password"}' \
        | jq -r .jwt)

      COMMUNITY_ID=$(curl -fsSk -X POST ${baseUrl}/api/v3/community \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $JWT" \
        -d '{"name": "general", "title": "General Discussion"}' \
        | jq -r .community_view.community.id)

      curl -fsSk -X POST ${baseUrl}/api/v3/post \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $JWT" \
        -d "{\"name\": \"Hello Lemmy\", \"community_id\": $COMMUNITY_ID, \"body\": \"First post!\"}"

      curl -fsSk ${baseUrl}/api/v3/post/list
      ```

      ##### RSS Feeds

      Fetch RSS feeds for all posts or a specific community:

      ```bash
      curl -k ${baseUrl}/feeds/all.xml
      curl -k ${baseUrl}/feeds/c/general.xml
      ```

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

    services = {
      components = {
        lemmy = {
          process = {
            configData."config.hjson" = {
              source = ./config.hjson;
              path = "config.hjson";
              secrets = [ "admin-password" ];
            };

            command = pkgs.writeShellScriptBin "lemmy_server" ''
              export LEMMY_CONFIG_LOCATION="''${LEMMY_CONFIG_LOCATION:-$XDG_CONFIG_HOME/config.hjson}"
              exec ${lib.getExe pkgs.lemmy-server} "$@"
            '';
          };

          secrets.admin-password = {
            value = "insecure-default-password";
            description = "Password of the initial administrator account.";
          };

          endpoints = {
            api = {
              port = backendPort;
              proxy.path = "/api/";
            };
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
              LEMMY_UI_LEMMY_EXTERNAL_HOST = app.services.reverseProxy.publicDomain;
              LEMMY_UI_HTTPS = "true";
              NODE_ENV = "production";
            };
          };

          endpoints = {
            web = {
              port = uiPort;
              proxy.path = "/";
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
      };

      runtimes = {
        container = {
          enable = true;
          components = {
            lemmy.packages = [
              pkgs.bash # required for entering the container
              pkgs.coreutils # required for basic utilities
              pkgs.curl
              pkgs.lemmy-server
            ];
            lemmy-ui.packages = [
              pkgs.bash # required for entering the container
              pkgs.coreutils # required for basic utilities
              pkgs.curl
            ];
          };
          resources = {
            database.nixosConfig = {
              services.postgresql.enableTCPIP = true;
              services.postgresql.authentication = ''
                host all all 0.0.0.0/0 trust
                host all all ::0/0 trust
              '';
            };
            reverse-proxy.nixosConfig = reverseProxyConfig;
          };
        };

        nixos = {
          enable = true;
          packages = [
            pkgs.curl
            pkgs.lemmy-server
          ];
          nixosConfig = lib.mkMerge [
            {
              services.postgresql.authentication = ''
                local all all trust
                host all all 127.0.0.1/32 trust
                host all all ::1/128 trust
              '';
            }
            reverseProxyConfig
          ];
        };
      };
    };

    test.services = {
      packages = [ pkgs.curl ];
      # Loading all four container images (PostgreSQL, Lemmy, Lemmy-UI, nginx)
      # exceeds the default 4 GiB disk in the container test VM.
      nixosConfig.virtualisation.diskSize = lib.mkForce 8192;
      script = ''
        curl="curl --insecure --retry 10 --retry-max-time 120 --retry-all-errors"

        $curl -fs "https://localhost" | grep -i "Lemmy" > /dev/null
        $curl -fs -o /dev/null "https://localhost/static/${pkgs.lemmy-ui.version}/js/client.js"
        $curl -fs "https://localhost/api/v3/site" | grep '"Lemmy"' > /dev/null
        $curl -fs "https://localhost/nodeinfo/2.1" | grep '"lemmy"' > /dev/null
        $curl -fs -H "Accept: application/activity+json" "https://localhost/" | grep "Application" > /dev/null
        $curl -fs -X POST \
          -H "Content-Type: application/json" \
          -d '{"username_or_email":"admin","password":"insecure-default-password"}' \
          "https://localhost/api/v3/user/login" | grep '"jwt"' > /dev/null
      '';
    };
  };
}
