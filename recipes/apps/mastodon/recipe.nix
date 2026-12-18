{
  forge-lib,
  lib,
  pkgs,
  config,
  ...
}:
let
  app = config.apps.mastodon;

  inherit (app.parameters)
    port
    adminEmail
    smtpServer
    smtpPort
    ;

  # The default administrator password (in containers, in the NixOS VM and in tests).
  adminPassword = app.services.components.web.secrets.admin-password.value;
  smtpFromAddress =
    if app.parameters.smtpFromAddress == "" then
      "mastodon@${reverseProxy.publicDomain}"
    else
      app.parameters.smtpFromAddress;

  inherit (app.services) reverseProxy;
  usageSnippets = forge-lib.snippets.usage app;

  # Mastodon is served by the reverse proxy.
  mastodonUrl = reverseProxy.localUrl;

  # Media files can be large. The web server of Mastodon has its own limit.
  # Send uploads to Mastodon directly, without a copy in the proxy.
  proxyConfig =
    { config, ... }:
    {
      services.nginx.virtualHosts.${config.forge.apps.mastodon.reverseProxy.domain}.extraConfig = ''
        client_max_body_size 0;
        proxy_request_buffering off;
      '';
    };

  adminEmailDomain = lib.last (lib.splitString "@" adminEmail);

  mastodon = pkgs.pkgsOriginal.mastodon;

  # Internal ports of the service components and resources. The components and the
  # resources find each other by name, for example `web` or `postgres`.
  ports = {
    web = 3000;
    streaming = 4000;
    garage-s3 = 3900;
    garage-rpc = 3901;
    garage-web = 3902;
  };

  # Object storage for the media files. All components use the same storage.
  # Credentials for evaluation only. Do not use these values in production.
  # These credentials are not application secrets, because the `garage` resource imports the key and resources cannot read component secrets.
  # Garage is only on the internal network.
  s3 = {
    bucket = "mastodon";
    region = "garage";
    # Garage gets the bucket name from the `Host` header of a web request.
    webDomain = "mastodon.web.garage";
    keyId = "GK6d6173746f646f6e64656d6f";
    secretKey = "0e1b6c3a54b2a1d9b8f4c6e7d2a3f5b8c9e0d1f2a3b4c5d6e7f8091a2b3c4d5e";
  };

  # Environment of all service components.
  # It is equivalent to the environment of the NixOS module `services.mastodon`.
  environment = {
    RAILS_ENV = "production";
    NODE_ENV = "production";
    # The start scripts make `WEB_DOMAIN` and `S3_ALIAS_HOST` from the public address.
    PUBLIC_URL = reverseProxy.publicUrl;
    LOCAL_DOMAIN = reverseProxy.publicDomain;
    DB_HOST = "postgres";
    DB_PORT = 5432;
    DB_USER = "mastodon";
    DB_NAME = "mastodon";
    REDIS_HOST = "redis";
    REDIS_PORT = 6379;
    SMTP_SERVER = smtpServer;
    SMTP_PORT = smtpPort;
    SMTP_FROM_ADDRESS = smtpFromAddress;
    S3_ENABLED = "true";
    S3_BUCKET = s3.bucket;
    S3_ENDPOINT = "http://garage:${toString ports.garage-s3}";
    S3_REGION = s3.region;
    S3_FORCE_SINGLE_REQUEST = "true";
    S3_PROTOCOL = "https";
    AWS_ACCESS_KEY_ID = s3.keyId;
    AWS_SECRET_ACCESS_KEY = s3.secretKey;
    ES_ENABLED = "false";
  };

  # Secrets of the Rails application. The `web` and the `sidekiq` components must use the same values.
  # Containers use the default values. In NixOS deployments, `sidekiq` reads the secret files of `web` (see `runtimes.nixos.nixosConfig`).
  railsSecrets = {
    secret-key-base = {
      value = "8d872132f869ff60ef746e36cde7de30b7c1949aa4ead89b7afdda2a88d4fcebd06e8c0c861a3cd8e0e063b997e97a806c7417572a2ecbda52e1f503c1d303f7";
      description = "Secret key which signs the sessions and the cookies, 64 bytes hex encoded.";
      environment = "SECRET_KEY_BASE";
      generator = "${pkgs.openssl}/bin/openssl rand -hex 64";
    };
    active-record-encryption-deterministic-key = {
      value = "jjzdzcUaoIuvznnlsxbISBIztzfPPfjP";
      description = "Key which encrypts database columns with deterministic encryption.";
      environment = "ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY";
    };
    active-record-encryption-key-derivation-salt = {
      value = "2iNk5RyhDSMtqmX0X4e0l5nXznNLRmQa";
      description = "Salt which derives the encryption keys of database columns.";
      environment = "ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT";
    };
    active-record-encryption-primary-key = {
      value = "kvbGru1JvBq8EVuTkXQh2jwqJrLwm3JK";
      description = "Key which encrypts database columns, for example the two-factor authentication secrets.";
      environment = "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY";
    };
    # The private key and the public key must agree, thus they are in one secret.
    vapid-keys = {
      value = ''
        VAPID_PRIVATE_KEY=5h2jZOskmoqXU3wHo9LynuYBD84JvqNbULhw6uVBIzw=
        VAPID_PUBLIC_KEY=BJRLvUnvJaxajd2JgMgCyvpvPfTIq1JOTg-oM5qQgM88-QFQI64amEgh8uaR7sLZQhVEk02r5LwsSWlnJRS4PUw='';
      description = "Key pair for Web Push notifications: a `VAPID_PRIVATE_KEY=<key>` line and a `VAPID_PUBLIC_KEY=<key>` line, as `rake mastodon:webpush:generate_vapid_key` prints them.";
      # A P-256 key pair. The keys are the raw private key (32 bytes) and the uncompressed public key (65 bytes), URL-safe base64 encoded.
      generator = toString (
        pkgs.writeShellScript "mastodon-generate-vapid-keys" ''
          set -eo pipefail
          export PATH=${
            lib.makeBinPath [
              pkgs.openssl
              pkgs.coreutils
            ]
          }
          key=$(openssl ecparam -name prime256v1 -genkey -noout)
          # The DER private key has 7 bytes before the raw private key.
          private=$(openssl ec -outform DER <<< "$key" 2>/dev/null | tail -c +8 | head -c 32 | basenc --base64url --wrap=0)
          # The uncompressed public key is at the end of the DER public key.
          public=$(openssl ec -pubout -outform DER <<< "$key" 2>/dev/null | tail -c 65 | basenc --base64url --wrap=0)
          printf 'VAPID_PRIVATE_KEY=%s\nVAPID_PUBLIC_KEY=%s\n' "$private" "$public"
        ''
      );
    };
  };

  # Make a start script that runs in the Mastodon package directory.
  # The script sets `PATH`, because the container runtime does not set it.
  # If the component has the `vapid-keys` secret, the script exports the keys.
  mkCommand =
    name: packages: script:
    pkgs.writeShellScriptBin "mastodon-${name}" ''
      set -e
      export PATH=${lib.makeBinPath ([ mastodon ] ++ packages)}''${PATH:+:$PATH}
      export LD_PRELOAD=${pkgs.jemalloc}/lib/libjemalloc.so
      # The host of the public address, with the port if it is not the default port.
      # The links, the live updates and the passkeys use it.
      export WEB_DOMAIN=''${PUBLIC_URL#https://}
      # The media URLs point to the `/system/` path of the web server, which sends the requests to Garage.
      export S3_ALIAS_HOST=$WEB_DOMAIN/system
      if [ -n "''${CREDENTIALS_DIRECTORY:-}" ] && [ -e "$CREDENTIALS_DIRECTORY/vapid-keys" ]; then
        while IFS= read -r line || [ -n "$line" ]; do
          case "$line" in
            VAPID_PRIVATE_KEY=* | VAPID_PUBLIC_KEY=*) export "$line" ;;
          esac
        done < "$CREDENTIALS_DIRECTORY/vapid-keys"
      fi
      cd ${mastodon}
      ${script}
    '';

  # Make a start script of a Rails component, with the temporary files in the state directory.
  # The `/tmp` directory of a container has a limit of 64 MB. This is too small for the Bootsnap cache and the media uploads.
  # The script sets `TMPDIR`, because the container entry point uses `TMPDIR` before this directory exists.
  mkRailsCommand =
    name: stateDir: packages: script:
    mkCommand name packages ''
      export TMPDIR=${stateDir}/tmp
      export BOOTSNAP_CACHE_DIR=$TMPDIR/cache
      ${pkgs.coreutils}/bin/mkdir -p "$TMPDIR"
      # The default method of Mastodon is `plain`, which fails if there is no login.
      if [ -z "''${SMTP_LOGIN:-}" ]; then
        export SMTP_AUTH_METHOD=''${SMTP_AUTH_METHOD:-none}
      fi
      ${script}
    '';

  # PNG image for the media upload test. Its size is approximately 12 MB, because noise does not compress.
  # This is larger than the default limit of the proxy, and smaller than the limit of Mastodon (16 MB).
  testImage = pkgs.runCommand "mastodon-test.png" { } ''
    head -c $((2200 * 1800 * 3)) /dev/urandom \
      | ${lib.getExe pkgs.ffmpeg-headless} -f rawvideo -pixel_format rgb24 -video_size 2200x1800 -i - -frames:v 1 $out
  '';

  # SMTP server for the email test. It prints the emails that it receives.
  testSmtpServer = pkgs.python3.withPackages (ps: [ ps.aiosmtpd ]);

  healthcheck = port: path: {
    enable = true;
    test = [
      (lib.getExe pkgs.curl)
      "--fail"
      "--silent"
      "http://localhost:${toString port}${path}"
    ];
    # The container image includes only these packages.
    packages = [ pkgs.curl ];
    interval = "5s";
    timeout = "5s";
    startPeriod = "10s";
    retries = 120;
  };
in
{
  pkgs.mastodon = {
    build.builders.identity = {
      enable = true;
      derivation = mastodon;
    };
  };

  apps.mastodon = {
    displayName = "Mastodon";
    description = "Decentralized social network server, part of the fediverse.";
    longDescription = ''
      Mastodon is a free and decentralized social network server.
      Users publish short posts with text, images and videos, and follow other users.
      Mastodon uses the ActivityPub protocol, thus it can connect to other servers in the fediverse.
    '';
    categories = with forge-lib.categories; [ Network ];
    usage = ''
      The web interface is available on [${mastodonUrl}](${mastodonUrl}).
      The first start prepares the database. This can take some minutes.
      Log in on [${mastodonUrl}/auth/sign_in](${mastodonUrl}/auth/sign_in) with the email `${adminEmail}` and the password `${adminPassword}`.
      This account has the `Owner` role.

      ${usageSnippets.self-signed-certificate}

      The server can federate with other servers only if it has a public domain and a valid certificate.
      The domain is part of the user addresses, for example `@alice@example.org`. Do not change it after the first start.
      The uploaded media files are in a Garage object storage, which uses a fixed access key.
      The default configuration does not have an SMTP server, thus Mastodon cannot send emails.
      Before you use Mastodon in production, change the `adminEmail` parameter.
      To send emails, set the `smtpServer`, `smtpPort` and `smtpFromAddress` parameters. If the SMTP server requires a login, set the `SMTP_LOGIN` and `SMTP_PASSWORD` environment variables of the service components. Do not put the SMTP password in a parameter, because parameters are stored in the Nix store.
    '';

    icon = ./icon.svg;

    links = {
      website = "https://joinmastodon.org";
      source = "https://github.com/mastodon/mastodon";
      docs = "https://docs.joinmastodon.org";
    };

    parameters = {
      port = {
        value = 8080;
        description = "Internal port of the Mastodon web interface, served by the reverse proxy.";
      };
      adminEmail = {
        value = "admin@localhost";
        description = "Email address of the administrator account. The first start creates this account.";
      };
      smtpServer = {
        value = "localhost";
        description = "Host name of the SMTP server that sends the emails.";
      };
      smtpPort = {
        value = 25;
        description = "Port of the SMTP server.";
      };
      smtpFromAddress = {
        value = "";
        description = "Sender address of the emails. If empty, it is `mastodon@` with the domain of the reverse proxy.";
      };
    };

    ngi.grants = {
      Entrust = [ "Mastodon-Quoting" ];
      Commons = [ "Mastodon-for-institutions" ];
      Review = [ "Mastodon" ];
    };

    services = {
      # Rails web application. It also prepares the database.
      components.web = {
        process = {
          command = mkRailsCommand "web" "/var/lib/mastodon" [ pkgs.ffmpeg-headless pkgs.file ] ''
            exec puma -C config/puma.rb
          '';
          environment = environment // {
            BIND = "0.0.0.0";
            PORT = ports.web;
            WEB_CONCURRENCY = 2;
            MAX_THREADS = 5;
          };
          # Load the database schema on the first start, then apply migrations.
          # The same steps are in the `mastodon-init-db` service of the NixOS module.
          preStart = lib.getExe (
            mkRailsCommand "init-db" "/var/lib/mastodon" [ pkgs.postgresql ] ''
              export PGHOST=$DB_HOST PGPORT=$DB_PORT PGUSER=$DB_USER PGDATABASE=$DB_NAME
              tables=$(psql -t --csv -c "select count(*) from pg_class c \
                join pg_namespace s on s.oid = c.relnamespace \
                where s.nspname not in ('pg_catalog', 'pg_toast', 'information_schema') \
                and s.nspname not like 'pg_temp%';")
              if [ "$tables" -eq 0 ]; then
                echo "Seeding database"
                SAFETY_ASSURED=1 rails db:schema:load
                rails db:seed
              else
                echo "Migrating database"
                rails db:migrate
              fi

              # Create the demo administrator account.
              if [ ! -e /var/lib/mastodon/.demo-admin ]; then
                # Skip the DNS check of the email domain.
                EMAIL_DOMAIN_ALLOWLIST=${lib.escapeShellArg adminEmailDomain} tootctl accounts create admin \
                  --email ${lib.escapeShellArg adminEmail} --confirmed --approve --role Owner \
                  || echo "The demo administrator account exists"
                ADMIN_EMAIL=${lib.escapeShellArg adminEmail} ADMIN_PASSWORD="$(< "$CREDENTIALS_DIRECTORY"/admin-password)" rails runner \
                  "User.find_by!(email: ENV['ADMIN_EMAIL']).update!(password: ENV['ADMIN_PASSWORD'])"
                touch /var/lib/mastodon/.demo-admin
              fi
            ''
          );
          user = "non-privileged";
          stateDir = "/var/lib/mastodon";
        };
        secrets = railsSecrets // {
          admin-password = {
            value = "mastodon-admin";
            description = "Password of the administrator account (at least 8 characters). The first start sets this password.";
          };
        };
        healthcheck = healthcheck ports.web "/health";
      };

      # Node.js server for live updates.
      components.streaming = {
        process = {
          command = mkCommand "streaming" [ ] ''
            exec ./run-streaming.sh
          '';
          environment = environment // {
            BIND = "0.0.0.0";
            PORT = ports.streaming;
          };
          user = "non-privileged";
          stateDir = "/var/lib/mastodon-streaming";
        };
        healthcheck = healthcheck ports.streaming "/api/v1/streaming/health";
        dependsOn = [ "web" ];
      };

      # Background jobs.
      components.sidekiq = {
        process = {
          command =
            mkRailsCommand "sidekiq" "/var/lib/mastodon-sidekiq"
              [
                pkgs.ffmpeg-headless
                pkgs.file
              ]
              ''
                exec sidekiq -c 5 -r ${mastodon}
              '';
          environment = environment // {
            DB_POOL = 5;
          };
          user = "non-privileged";
          stateDir = "/var/lib/mastodon-sidekiq";
        };
        secrets = railsSecrets;
        dependsOn = [ "web" ];
      };

      resources.postgres.nixosConfig = {
        services.postgresql = {
          enable = true;
          ensureDatabases = [ "mastodon" ];
          ensureUsers = [
            {
              name = "mastodon";
              ensureDBOwnership = true;
            }
          ];
        };
      };

      resources.redis.nixosConfig = {
        services.redis.servers.mastodon = {
          enable = true;
          port = 6379;
        };
      };

      # S3 compatible object storage for the media files.
      # The setup service makes the cluster layout, the access key and the bucket before the components start.
      resources.garage.nixosConfig =
        { config, ... }:
        {
          services.garage = {
            enable = true;
            package = pkgs.garage_2;
            settings = {
              replication_factor = 1;
              rpc_bind_addr = "[::]:${toString ports.garage-rpc}";
              # Secret for evaluation only. Do not use this value in production.
              rpc_secret = "5d1c5e8fd2b5cbd0a7fb5c0e0b9e3bdbd9d5d0f4c38a9cfd8c3e4a7b1c2d3e4f";
              s3_api = {
                s3_region = s3.region;
                api_bind_addr = "[::]:${toString ports.garage-s3}";
              };
              s3_web = {
                bind_addr = "[::]:${toString ports.garage-web}";
                root_domain = ".web.garage";
              };
            };
          };
          systemd.services.garage-setup = {
            description = "Prepare the Garage storage for Mastodon";
            wantedBy = [ "multi-user.target" ];
            before = [ "multi-user.target" ];
            after = [ "garage.service" ];
            requires = [ "garage.service" ];
            path = [ config.services.garage.package ];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
            };
            # All steps are idempotent.
            script = ''
              until garage status >/dev/null 2>&1; do sleep 1; done
              if garage layout show | grep -q "Current cluster layout version: 0"; then
                garage layout assign -z dc1 -c 1G "$(garage node id -q | cut -d@ -f1)"
                garage layout apply --version 1
              fi
              garage key info mastodon >/dev/null 2>&1 \
                || garage key import --yes -n mastodon ${s3.keyId} ${s3.secretKey}
              garage bucket info ${s3.bucket} >/dev/null 2>&1 || garage bucket create ${s3.bucket}
              garage bucket allow --read --write --owner ${s3.bucket} --key mastodon
              # Let the web endpoint serve the media files without authentication.
              garage bucket website --allow ${s3.bucket}
            '';
          };
        };

      # Web server of Mastodon, behind the reverse proxy.
      # It serves the static files and sends the other requests to the components and to Garage.
      # It keeps the `Host` and `X-Forwarded-Proto` headers of the reverse proxy, because the CSRF protection of Rails compares them to the `Origin` header.
      resources.nginx = {
        role = "frontend";
        endpoints.web = {
          inherit port;
          proxy.path = "/";
        };
        nixosConfig =
          let
            proxyHeaders = ''
              proxy_set_header Host $host$mastodon_request_port;
              proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            '';
          in
          {
            services.nginx = {
              enable = true;
              # Port of the request with a colon, or empty. `$host` does not include the port.
              appendHttpConfig = ''
                map $http_host $mastodon_request_port {
                  "~:(?<port>[0-9]+)$" ":$port";
                  default "";
                }
              '';
              virtualHosts.mastodon = {
                listen = [
                  {
                    addr = "0.0.0.0";
                    inherit port;
                  }
                  {
                    addr = "[::]";
                    inherit port;
                  }
                ];
                root = "${mastodon}/public/";
                # The limit of Mastodon for video files.
                extraConfig = ''
                  client_max_body_size 99m;
                '';
                locations."/system/" = {
                  proxyPass = "http://garage:${toString ports.garage-web}/";
                  recommendedProxySettings = false;
                  extraConfig = ''
                    proxy_set_header Host ${s3.webDomain};
                  '';
                };
                locations."/".tryFiles = "$uri @proxy";
                locations."@proxy" = {
                  proxyPass = "http://web:${toString ports.web}";
                  proxyWebsockets = true;
                  recommendedProxySettings = false;
                  extraConfig = proxyHeaders;
                };
                locations."/api/v1/streaming" = {
                  proxyPass = "http://streaming:${toString ports.streaming}";
                  proxyWebsockets = true;
                  recommendedProxySettings = false;
                  extraConfig = proxyHeaders;
                };
              };
            };
          };
      };

      runtimes = {
        container = {
          enable = true;
          # The components connect over the container network.
          resources.postgres.nixosConfig = {
            services.postgresql.enableTCPIP = true;
            services.postgresql.authentication = ''
              host all all 0.0.0.0/0 trust
              host all all ::0/0 trust
            '';
          };
          resources.redis.nixosConfig = {
            services.redis.servers.mastodon = {
              bind = null;
              settings.protected-mode = "no";
            };
          };
          resources.reverse-proxy.nixosConfig = proxyConfig;
        };
        nixos = {
          enable = true;
          vm.memorySize = 4096;
          nixosConfig =
            { config, ... }:
            let
              cfg = config.forge.apps.mastodon;
            in
            {
              imports = [ proxyConfig ];
              services.postgresql.authentication = ''
                host all all 127.0.0.1/32 trust
                host all all ::1/128 trust
              '';
              # NixOS deployments generate the secrets of each component separately.
              # Thus `sidekiq` reads the secret files of `web`, unless a secrets manager sets them.
              forge.apps.mastodon.secrets.sidekiq = lib.mkIf (!cfg.useDefaultSecrets) (
                lib.mapAttrs (name: _: lib.mkDefault cfg.secrets.web.${name}) railsSecrets
              );
            };
        };
      };
    };

    test.services.nixosConfig.virtualisation = {
      memorySize = 4096;
      # The three component images of Mastodon do not fit on the default disk of the container test.
      diskSize = lib.mkForce 30720;
    };
    test.services.script = ''
      # Through the reverse proxy, with a self-signed certificate
      curl="curl --insecure --retry 60 --retry-max-time 600 --retry-all-errors --fail"
      base=https://localhost
      # In containers, the public address has the forwarded port.
      if command -v podman >/dev/null; then
        base=${mastodonUrl}
      fi

      instance=$($curl $base/api/v1/instance)
      echo "$instance" | grep '"title":"Mastodon"' >/dev/null
      # The live updates use the public address.
      echo "$instance" | grep "\"streaming_api\":\"wss://''${base#https://}\"" >/dev/null
      $curl $base/about | grep -i "mastodon" >/dev/null
      $curl $base/api/v1/streaming/health | grep "OK" >/dev/null

      # Log in as the demo administrator.
      jar=$(mktemp)
      token=$($curl --cookie-jar "$jar" $base/auth/sign_in \
        | grep -o 'name="authenticity_token" value="[^"]*"' | sed 's/.*value="//; s/"$//')
      # Send the `Origin` header like a web browser.
      $curl --cookie "$jar" --cookie-jar "$jar" $base/auth/sign_in \
        -H "Origin: $base" \
        --data-urlencode authenticity_token="$token" \
        --data-urlencode user[email]=${lib.escapeShellArg adminEmail} \
        --data-urlencode user[password]=${lib.escapeShellArg adminPassword} >/dev/null
      $curl --cookie "$jar" $base/settings/profile | grep "auth/sign_out" >/dev/null

      # Upload a large media file with the access token of the web interface.
      # Then get the file through the web server.
      access_token=$($curl --cookie "$jar" $base/home \
        | grep -o '"access_token":"[^"]*"' | sed 's/.*:"//; s/"$//')
      auth="Authorization: Bearer $access_token"
      media_id=$($curl -H "$auth" -F file=@${testImage} $base/api/v2/media \
        | grep -o '"id":"[^"]*"' | head -n 1 | sed 's/.*:"//; s/"$//')
      url=""
      for _ in $(seq 1 60); do
        url=$($curl -H "$auth" $base/api/v1/media/"$media_id" \
          | grep -o '"url":"[^"]*"' | head -n 1 | sed 's/.*:"//; s/"$//')
        [ -n "$url" ] && break
        sleep 2
      done
      echo "Media URL: $url"
      case "$url" in
        "$base"/system/*) ;;
        *) echo "Unexpected media URL"; exit 1 ;;
      esac
      $curl --output /dev/null --write-out "%{content_type}" "$url" | grep "^image/png" >/dev/null

      # The live updates operate over WebSocket.
      # The connection stays open after the upgrade, thus curl stops at the time limit.
      response=$(curl --insecure --silent --include --http1.1 --max-time 5 \
        -H "Connection: Upgrade" \
        -H "Upgrade: websocket" \
        -H "Sec-WebSocket-Version: 13" \
        -H "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" \
        "$base/api/v1/streaming?access_token=$access_token&stream=user" | tr -d '\0' || true)
      echo "$response" | grep "101 Switching Protocols" >/dev/null

      # Send an email through an SMTP server that does not require a login.
      # The default SMTP server is `localhost`. In containers, this is the network of the `sidekiq` container.
      netns=()
      if command -v podman >/dev/null; then
        netns=(nsenter --net --target "$(podman inspect --format '{{.State.Pid}}' mastodon_sidekiq_1)")
      fi
      mails=$(mktemp)
      PYTHONUNBUFFERED=1 "''${netns[@]}" ${testSmtpServer}/bin/python -m aiosmtpd --nosetuid \
        --listen localhost:${toString smtpPort} >"$mails" 2>&1 </dev/null &
      trap "kill $!" EXIT
      jar=$(mktemp)
      token=$($curl --cookie-jar "$jar" $base/auth/password/new \
        | grep -o 'name="authenticity_token" value="[^"]*"' | sed 's/.*value="//; s/"$//')
      $curl --cookie "$jar" $base/auth/password \
        -H "Origin: $base" \
        --data-urlencode authenticity_token="$token" \
        --data-urlencode user[email]=${lib.escapeShellArg adminEmail} >/dev/null
      for _ in $(seq 1 30); do
        grep "^To: ${adminEmail}" "$mails" >/dev/null && break
        sleep 2
      done
      cat "$mails"
      grep "^To: ${adminEmail}" "$mails" >/dev/null
    '';
  };
}
