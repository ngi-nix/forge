{
  forge-lib,
  config,
  lib,
  pkgs,
  ...
}:
let
  app = config.apps.peertube;
  component = app.services.components.peertube;
  stateDir = "/var/lib/peertube";

  inherit (app.parameters)
    port
    smtpHostname
    smtpPort
    ;

  inherit (app.services) reverseProxy;
  usageSnippets = forge-lib.snippets.usage app;

  # PeerTube is served by the reverse proxy.
  peertubeUrl = reverseProxy.localUrl;

  smtpFromAddress =
    if app.parameters.smtpFromAddress == "" then
      "peertube@${reverseProxy.publicDomain}"
    else
      app.parameters.smtpFromAddress;

  # Videos can be large. PeerTube has its own limits.
  # Send uploads to PeerTube directly, without a copy in the proxy.
  proxyConfig =
    { config, ... }:
    {
      services.nginx.virtualHosts.${config.forge.apps.peertube.reverseProxy.domain}.extraConfig = ''
        client_max_body_size 0;
        proxy_request_buffering off;
      '';
    };

  adminPassword = component.secrets.admin-password.value;

  peertube = pkgs.pkgsOriginal.peertube;

  # The `config` library reads these settings from environment variables.
  # The address of the instance is known only when the service starts.
  environmentConfigFile = (pkgs.formats.json { }).generate "custom-environment-variables.json" {
    secrets.peertube = component.secrets.secret.environment;
    webserver = {
      hostname = "PEERTUBE_WEBSERVER_HOSTNAME";
      port = {
        __name = "PEERTUBE_WEBSERVER_PORT";
        __format = "json";
      };
    };
    smtp.from_address = "PEERTUBE_SMTP_FROM";
  };

  # Settings as in the NixOS module `services.peertube`.
  configFile = (pkgs.formats.json { }).generate "production.json" {
    listen = {
      # Accept connections from outside the container.
      hostname = "0.0.0.0";
      inherit port;
    };
    # PeerTube makes the URLs of the instance from these values.
    # The host name and the port come from environment variables.
    webserver.https = true;
    # Use the address of the client from the reverse proxy.
    trust_proxy = [
      "loopback"
      "linklocal"
      "uniquelocal"
    ];
    database = {
      hostname = "database";
      port = 5432;
      name = "peertube";
      username = "peertube";
      password = "";
    };
    redis = {
      hostname = "redis";
      port = 6379;
    };
    # If the host name is `null`, PeerTube does not send emails.
    smtp = {
      hostname = if smtpHostname == "" then null else smtpHostname;
      port = smtpPort;
      # Port 465 uses TLS. Other ports, for example 587, use StartTLS.
      tls = smtpPort == 465;
    };
    storage = lib.genAttrs' [
      "tmp"
      "tmp_persistent"
      "bin"
      "avatars"
      "logs"
      "web_videos"
      "streaming_playlists"
      "original_video_files"
      "redundancy"
      "thumbnails"
      "storyboards"
      "previews"
      "captions"
      "torrents"
      "cache"
      "plugins"
      "client_overrides"
      "well_known"
      "uploads"
    ] (name: lib.nameValuePair name "${stateDir}/storage/${lib.replaceStrings [ "_" ] [ "-" ] name}/");
    import.videos.http.youtube_dl_release.python_path = lib.getExe pkgs.python3;
  };
in
{
  pkgs.peertube = {
    build.builders.identity = {
      enable = true;
      derivation = peertube;
    };
  };

  apps.peertube = {
    displayName = "PeerTube";
    description = "Decentralized video platform.";
    longDescription = ''
      PeerTube is a video hosting and live streaming platform.
      PeerTube instances connect to each other with ActivityPub, thus users can follow channels and comment on videos of other instances.
      Viewers can share the video data with peer-to-peer streaming, which decreases the load on the server.
    '';
    usage = ''
      The web interface is available on [${peertubeUrl}](${peertubeUrl}).
      Log in with the user `root` and the password `${adminPassword}`.

      ${usageSnippets.self-signed-certificate}

      To send emails, set the `smtpHostname`, `smtpPort` and `smtpFromAddress` parameters. If the SMTP server requires a login, give it in the `NODE_CONFIG` environment variable of the `peertube` service component, for example `{"smtp":{"username":"...","password":"..."}}`. Do not put the SMTP password in a parameter, because parameters are stored in the Nix store.
    '';

    categories = with forge-lib.categories; [ Video ];

    icon = ./icon.svg;

    parameters = {
      port = {
        value = 9000;
        description = "Internal port of the web interface, served by the reverse proxy.";
      };
      smtpHostname = {
        value = "";
        description = "Host name of the SMTP server that sends the emails. If empty, PeerTube does not send emails.";
      };
      smtpPort = {
        value = 465;
        description = "Port of the SMTP server. Port 465 uses TLS. Other ports, for example 587, use StartTLS.";
      };
      smtpFromAddress = {
        value = "";
        description = "Sender address of the emails. If empty, it is `peertube@` with the domain of the reverse proxy.";
      };
    };

    links = {
      website = "https://joinpeertube.org";
      source = "https://github.com/Chocobozzz/PeerTube";
      docs = "https://docs.joinpeertube.org";
    };

    ngi.grants = {
      Commons = [
        "PeerTube-for-Institutions"
        "PeerTube-Scalability"
      ];
      Entrust = [
        "PeerTube-mobile"
        "Peertube-Transcode"
      ];
      Review = [
        "PeerTube"
        "PeerTubeSearch"
      ];
    };

    services = {
      components.peertube = {
        process = {
          command = pkgs.writeShellScriptBin "peertube" ''
            set -e
            export PATH=${
              lib.makeBinPath [
                peertube.nodejs
                pkgs.ffmpeg-headless
                pkgs.openssl
                pkgs.coreutils
              ]
            }:$PATH

            # PeerTube writes changes from the administration interface to this directory.
            mkdir --parents ${stateDir}/config
            ln --symbolic --force ${peertube}/config/default.yaml ${stateDir}/config/default.yaml
            ln --symbolic --force ${configFile} ${stateDir}/config/production.json
            ln --symbolic --force ${environmentConfigFile} ${stateDir}/config/custom-environment-variables.json

            # The port of the public address, 443 if the address does not contain one.
            port=''${PUBLIC_URL##*:}
            case $port in
              //*) port=443 ;;
            esac
            export PEERTUBE_WEBSERVER_PORT=$port

            cd ${peertube}
            exec node dist/server
          '';
          environment = {
            NODE_CONFIG_DIR = "${stateDir}/config";
            NODE_ENV = "production";
            PUBLIC_URL = reverseProxy.publicUrl;
            PEERTUBE_WEBSERVER_HOSTNAME = reverseProxy.publicDomain;
            PEERTUBE_SMTP_FROM = smtpFromAddress;
            NODE_EXTRA_CA_CERTS = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
            HOME = stateDir;
            XDG_CACHE_HOME = "${stateDir}/cache";
            NPM_CONFIG_CACHE = "${stateDir}/cache/npm";
            NPM_CONFIG_PREFIX = "${peertube}";
            HF_HOME = "${stateDir}/cache/huggingface";
          };
        };
        secrets.secret = {
          value = "insecure-default-secret";
          description = "Secret of the instance (`secrets.peertube` in the PeerTube configuration), for example to encrypt the two-factor authentication secrets.";
          environment = "PEERTUBE_SECRET";
        };
        secrets.admin-password = {
          value = "peertube";
          description = "Initial password of the `root` user. PeerTube uses it only when it creates the `root` user.";
          environment = "PT_INITIAL_ROOT_PASSWORD";
        };
        endpoints.web = {
          inherit port;
          proxy.path = "/";
        };
        healthcheck = {
          enable = true;
          test = [
            "curl"
            "-fs"
            "http://localhost:${toString port}/api/v1/ping"
          ];
          packages = [ pkgs.curl ];
          startPeriod = "60s";
        };
      };

      # PeerTube connects as the owner of the `peertube` database.
      # Thus, it can create the `pg_trgm` and `unaccent` extensions.
      resources.database.nixosConfig = {
        services.postgresql = {
          enable = true;
          ensureDatabases = [ "peertube" ];
          ensureUsers = [
            {
              name = "peertube";
              ensureDBOwnership = true;
            }
          ];
        };
      };

      resources.redis.nixosConfig = {
        services.redis.servers.peertube = {
          enable = true;
          port = 6379;
        };
      };

      runtimes.container = {
        enable = true;
        # PeerTube runs commands such as `ffmpeg` through `/bin/sh`.
        # The NixOS runtime has `/bin/sh`, but the component image does not.
        components.peertube.packages = [ pkgs.bash ];
        # The component connects from a different container.
        resources.database.nixosConfig = {
          services.postgresql.enableTCPIP = true;
          services.postgresql.authentication = ''
            host all all 0.0.0.0/0 trust
            host all all ::0/0 trust
          '';
        };
        resources.redis.nixosConfig = {
          services.redis.servers.peertube = {
            bind = null;
            settings.protected-mode = "no";
          };
        };
        resources.reverse-proxy.nixosConfig = proxyConfig;
      };

      runtimes.nixos = {
        enable = true;
        nixosConfig = {
          imports = [ proxyConfig ];
          services.postgresql.authentication = ''
            host all all 127.0.0.1/32 trust
            host all all ::1/128 trust
          '';
        };
      };
    };

    # The PeerTube container image (about 2.4 GiB) is too large for the default disk of the test VM.
    test.services.nixosConfig.virtualisation.diskSize = lib.mkForce 16384;

    test.services.script = ''
      # Through the reverse proxy, with a self-signed certificate
      cd "$(mktemp -d)"
      curl="curl --insecure --fail --silent --retry 10 --retry-max-time 120 --retry-all-errors"
      url=https://localhost
      # In containers, the public address has the forwarded port.
      if command -v podman >/dev/null; then
        url=${peertubeUrl}
      fi

      # The service is up.
      $curl $url/api/v1/config | grep '"name":"PeerTube"' >/dev/null

      # The `root` user can log in.
      client=$($curl $url/api/v1/oauth-clients/local)
      client_id=$(echo "$client" | sed -E 's/.*"client_id":"([^"]*)".*/\1/')
      client_secret=$(echo "$client" | sed -E 's/.*"client_secret":"([^"]*)".*/\1/')

      token=$($curl $url/api/v1/users/token \
        --data client_id="$client_id" \
        --data client_secret="$client_secret" \
        --data grant_type=password \
        --data username=root \
        --data password=${lib.escapeShellArg adminPassword} \
        | sed -E 's/.*"access_token":"([^"]*)".*/\1/')
      $curl $url/api/v1/users/me --header "Authorization: Bearer $token" >me.json
      grep '"username":"root"' me.json >/dev/null

      # The links of the instance use the public address.
      grep "\"url\":\"$url/accounts/root\"" me.json >/dev/null

      # PeerTube accepts an upload that is larger than the default limit of the proxy.
      channel=$(${lib.getExe pkgs.jq} '.videoChannels[0].id' me.json)
      ${lib.getExe pkgs.ffmpeg-headless} -loglevel error -f lavfi -i testsrc2=size=1280x720:rate=25 \
        -t 4 -c:v libx264 -preset ultrafast -b:v 40M -minrate 40M -maxrate 40M -bufsize 40M \
        -x264-params nal-hrd=cbr -pix_fmt yuv420p video.mp4
      test "$(stat --format=%s video.mp4)" -gt 12000000
      $curl $url/api/v1/videos/upload --header "Authorization: Bearer $token" \
        --form name=demo --form channelId="$channel" --form "videofile=@video.mp4;type=video/mp4" \
        | grep '"uuid"' >/dev/null
    '';
  };
}
