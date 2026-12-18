{
  forge-lib,
  lib,
  pkgs,
  config,
  ...
}:
let
  app = config.apps.nextcloud;

  inherit (app.parameters)
    port
    adminUser
    smtpHost
    smtpPort
    smtpUser
    ;

  # The default administrator password (in containers, in the NixOS VM and in tests).
  adminPassword = app.services.components.nextcloud.secrets.admin-password.value;

  inherit (app.services) reverseProxy;
  usageSnippets = forge-lib.snippets.usage app;

  # Nextcloud is served by the reverse proxy.
  nextcloudUrl = reverseProxy.localUrl;

  # The user name and the domain of the sender address.
  smtpFrom =
    if app.parameters.smtpFromAddress == "" then
      [
        "nextcloud"
        reverseProxy.publicDomain
      ]
    else
      lib.splitString "@" app.parameters.smtpFromAddress;

  # Files can be large. The web server of Nextcloud has its own limit.
  # Send uploads to Nextcloud directly, without a copy in the proxy.
  proxyConfig =
    { config, ... }:
    {
      services.nginx.virtualHosts.${config.forge.apps.nextcloud.reverseProxy.domain}.extraConfig = ''
        client_max_body_size 0;
        proxy_request_buffering off;
      '';
    };

  nextcloud = pkgs.pkgsOriginal.nextcloud35;

  # The PHP extensions and settings are equivalent to the NixOS module `services.nextcloud`.
  php = pkgs.php84.buildEnv {
    extensions =
      { enabled, all }:
      enabled
      ++ (with all; [
        bz2
        intl
        sodium
        apcu
        redis
      ]);
    extraConfig = ''
      output_buffering = 0
      expose_php = Off
      error_reporting = E_ALL & ~E_DEPRECATED & ~E_STRICT
      display_errors = stderr
      memory_limit = 512M
      upload_max_filesize = 512M
      post_max_size = 512M
      opcache.interned_strings_buffer = 8
      opcache.max_accelerated_files = 10000
      opcache.memory_consumption = 128
      opcache.revalidate_freq = 1
      opcache.fast_shutdown = 1
      apc.enable_cli = 1
      ; The container image does not have a `/tmp` directory.
      sys_temp_dir = ${stateDir}/tmp
      upload_tmp_dir = ${stateDir}/tmp
      session.save_path = ${stateDir}/tmp
    '';
  };

  stateDir = "/var/lib/nextcloud";

  # Internal port of the PHP FastCGI server. The web server finds it by the component name.
  fpmPort = 9000;

  # Make a PHP value from a Nix value.
  toPhp =
    value:
    if builtins.isBool value then
      lib.boolToString value
    else if builtins.isInt value then
      toString value
    else if builtins.isString value then
      "'${lib.escape [ "\\" "'" ] value}'"
    else if builtins.isList value then
      "[ ${lib.concatMapStringsSep ", " toPhp value} ]"
    else
      "[ ${lib.concatStringsSep ", " (lib.mapAttrsToList (k: v: "${toPhp k} => ${toPhp v}") value)} ]";

  # Settings that the parameters control. Nextcloud reads them in addition to `config.php`.
  # Nextcloud writes the generated secrets to `config.php` in the state directory, not to the Nix store.
  settings = {
    apps_paths = [
      {
        path = "${nextcloud}/apps";
        url = "/apps";
        writable = false;
      }
    ];
    # The apps directory is in the Nix store, thus the app store cannot install apps.
    appstoreenabled = false;
    trusted_domains = [ reverseProxy.publicDomain ];
    # Use the address of the client from the reverse proxy.
    trusted_proxies = [
      "127.0.0.0/8"
      "10.0.0.0/8"
      "172.16.0.0/12"
      "192.168.0.0/16"
      "::1/128"
      "fc00::/7"
    ];
    overwriteprotocol = "https";
    "overwrite.cli.url" = reverseProxy.publicUrl;
    tempdirectory = "${stateDir}/tmp";
    "memcache.local" = "\\OC\\Memcache\\APCu";
    "memcache.locking" = "\\OC\\Memcache\\Redis";
    redis = {
      host = "redis";
      port = 6379;
    };
    log_type = "errorlog";
    mail_smtpmode = if smtpHost == "" then "null" else "smtp";
    mail_smtphost = smtpHost;
    mail_smtpport = smtpPort;
    mail_smtpauth = smtpUser != "";
    mail_smtpname = smtpUser;
    mail_from_address = lib.head smtpFrom;
    mail_domain = lib.last smtpFrom;
  };

  # php-fpm must open `error_log` at start, but on the nixos runtime stderr is
  # a socket that it cannot open by path. Thus `--force-stderr` sends the log
  # to stderr.
  fpmConfig = pkgs.writeText "php-fpm.conf" ''
    [global]
    error_log = /dev/null
    daemonize = no

    [nextcloud]
    listen = 0.0.0.0:${toString fpmPort}
    pm = dynamic
    pm.max_children = 16
    pm.start_servers = 2
    pm.min_spare_servers = 2
    pm.max_spare_servers = 4
    pm.max_requests = 500
    ; Keep the environment, for example `NEXTCLOUD_CONFIG_DIR` and the `NC_*` variables.
    clear_env = no
    catch_workers_output = yes
    decorate_workers_output = no
  '';

  # Make a script with the PHP interpreter in `PATH`.
  # The script sets `PATH`, because the container runtime does not set it.
  mkCommand =
    name: packages: script:
    pkgs.writeShellScriptBin "nextcloud-${name}" ''
      set -e
      export PATH=${lib.makeBinPath ([ php ] ++ packages)}''${PATH:+:$PATH}
      ${script}
    '';

  occ = "php ${nextcloud}/occ";

  # Request `status.php` from the PHP FastCGI server at the address in the first
  # argument. `curl` cannot send FastCGI requests, thus the check uses `cgi-fcgi`.
  healthcheckScript = pkgs.writeShellApplication {
    name = "nextcloud-healthcheck";
    runtimeInputs = [
      pkgs.fcgi
      pkgs.gnugrep
    ];
    text = ''
      SCRIPT_NAME=/status.php \
        SCRIPT_FILENAME=${nextcloud}/status.php \
        REQUEST_METHOD=GET \
        cgi-fcgi -bind -connect "$1" \
        | grep -q '"installed":true'
    '';
  };
in
{
  pkgs.nextcloud = {
    build.builders.identity = {
      enable = true;
      derivation = nextcloud;
    };
  };

  apps.nextcloud = {
    displayName = "Nextcloud";
    description = "File hosting and collaboration platform.";
    longDescription = ''
      Nextcloud is a free file hosting and collaboration platform.
      Users keep their files, calendars and contacts on their own server, and synchronize them with desktop and mobile clients.
      Nextcloud supports WebDAV, CalDAV and CardDAV, thus many other clients can connect to it.
    '';
    categories = with forge-lib.categories; [
      Network
      Office
    ];
    usage = ''
      The web interface is available on [${nextcloudUrl}](${nextcloudUrl}).
      The first start prepares the database. This can take some minutes.
      Log in with the administrator account, created on the first start:

      - User name: `${adminUser}`
      - Password: `${adminPassword}`

      The WebDAV address of the files is `${nextcloudUrl}/remote.php/dav/files/${adminUser}/`.

      ${usageSnippets.self-signed-certificate}

      The app store is disabled, because the apps are in the Nix store.
      A background job runs the Nextcloud maintenance tasks each 5 minutes.
      The default configuration does not have an SMTP server, thus Nextcloud cannot send emails.
      To send emails, set the `smtpHost`, `smtpPort` and `smtpFromAddress` parameters. If the SMTP server requires a login, also set the `smtpUser` parameter and the `smtp-password` secret.

      > [!CAUTION]
      > Containers, the NixOS VM and the tests use the default administrator password above, which is public.
      > NixOS deployments generate a random password on the first boot.
      > The first start sets the administrator password. A later change of the secret does not change it. Change it in the web interface.
      > The database and Redis accept connections without a password.
    '';

    icon = ./icon.svg;

    links = {
      website = "https://nextcloud.com";
      source = "https://github.com/nextcloud/server";
      docs = "https://docs.nextcloud.com";
    };

    parameters = {
      port = {
        value = 8080;
        description = "Internal port of the Nextcloud web interface, served by the reverse proxy.";
      };
      adminUser = {
        value = "admin";
        description = "User name of the administrator account. The first start creates this account.";
      };
      smtpHost = {
        value = "";
        description = "Host name of the SMTP server that sends the emails. If empty, Nextcloud does not send emails.";
      };
      smtpPort = {
        value = 587;
        description = "Port of the SMTP server.";
      };
      smtpUser = {
        value = "";
        description = "User name for the login to the SMTP server. If empty, Nextcloud does not log in. The `smtp-password` secret is the password.";
      };
      smtpFromAddress = {
        value = "";
        description = "Sender address of the emails. If empty, it is `nextcloud@` with the domain of the reverse proxy.";
      };
    };

    services = {
      # PHP FastCGI server. It also prepares the database and runs the background jobs.
      components.nextcloud = {
        secrets.admin-password = {
          value = "nextcloud-admin";
          description = "Password of the administrator account. The first start sets this password.";
        };
        secrets.smtp-password = {
          value = "";
          description = "Password for the login to the SMTP server. Nextcloud uses it only if the `smtpUser` parameter is set.";
          environment = "NC_mail_smtppassword";
        };
        process = {
          command = mkCommand "fpm" [ ] ''
            # Run the background jobs each 5 minutes, as the `nextcloud-cron` service of the NixOS module.
            (
              while true; do
                sleep 300
                php -f ${nextcloud}/cron.php || echo "The background jobs failed"
              done
            ) &
            exec php-fpm --nodaemonize --force-stderr --fpm-config ${fpmConfig}
          '';
          configData."nix.config.php" = {
            path = "nix.config.php";
            text = ''
              <?php
              $CONFIG = ${toPhp settings};
            '';
          };
          environment = {
            NEXTCLOUD_CONFIG_DIR = "${stateDir}/config";
          };
          # Install Nextcloud on the first start, then apply updates.
          # The same steps are in the `nextcloud-setup` service of the NixOS module.
          preStart = lib.getExe (
            mkCommand "setup" [ pkgs.coreutils pkgs.gnugrep ] ''
              mkdir -p ${stateDir}/config ${stateDir}/data ${stateDir}/tmp
              chmod 0770 ${stateDir}/data
              ln -sf "$(readlink -f "$XDG_CONFIG_HOME"/nix.config.php)" ${stateDir}/config/nix.config.php

              status=$(${occ} status --output=json)
              if ! echo "$status" | grep -q '"installed":true'; then
                echo "Installing Nextcloud"
                rm -f ${stateDir}/config/config.php
                # The administrator password is visible in the process list while the installation runs, on the first start only.
                ${occ} maintenance:install \
                  --database pgsql \
                  --database-name nextcloud \
                  --database-host postgres \
                  --database-user nextcloud \
                  --database-pass "" \
                  --admin-user ${lib.escapeShellArg adminUser} \
                  --admin-pass "$(< "$CREDENTIALS_DIRECTORY"/admin-password)" \
                  --data-dir ${stateDir}/data
                ${occ} background:cron
              elif echo "$status" | grep -q '"needsDbUpgrade":true'; then
                echo "Updating Nextcloud"
                ${occ} upgrade
                ${occ} db:add-missing-indices
              fi
            ''
          );
          user = "non-privileged";
          inherit stateDir;
        };
        healthcheck = {
          enable = true;
          # Podman runs a test with only one element through `/bin/sh`, which is
          # not in the image. Thus the address is a separate element.
          test = [
            (lib.getExe healthcheckScript)
            "localhost:${toString fpmPort}"
          ];
          # The container image includes only these packages.
          packages = [ healthcheckScript ];
          interval = "5s";
          timeout = "5s";
          startPeriod = "10s";
          retries = 120;
        };
      };

      resources.postgres.nixosConfig = {
        services.postgresql = {
          enable = true;
          ensureDatabases = [ "nextcloud" ];
          ensureUsers = [
            {
              name = "nextcloud";
              ensureDBOwnership = true;
            }
          ];
        };
      };

      resources.redis.nixosConfig = {
        services.redis.servers.nextcloud = {
          enable = true;
          port = 6379;
        };
      };

      # The web server sends the PHP requests to the PHP FastCGI server and serves the static files.
      # Both use the same Nix store path, thus the script paths are the same.
      # The configuration is equivalent to the NixOS module `services.nextcloud`.
      resources.nginx = {
        role = "frontend";
        endpoints.web = {
          inherit port;
          proxy.path = "/";
        };
        nixosConfig =
          { config, ... }:
          {
            services.nginx = {
              enable = true;
              virtualHosts.nextcloud = {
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
                root = "${nextcloud}";
                locations = {
                  "= /robots.txt" = {
                    priority = 100;
                    extraConfig = ''
                      allow all;
                      access_log off;
                    '';
                  };
                  "= /" = {
                    priority = 100;
                    extraConfig = ''
                      if ( $http_user_agent ~ ^DavClnt ) {
                        return 302 /remote.php/webdav/$is_args$args;
                      }
                    '';
                  };
                  "^~ /.well-known" = {
                    priority = 210;
                    extraConfig = ''
                      absolute_redirect off;
                      location = /.well-known/carddav {
                        return 301 /remote.php/dav/;
                      }
                      location = /.well-known/caldav {
                        return 301 /remote.php/dav/;
                      }
                      location ~ ^/\.well-known/(?!acme-challenge|pki-validation) {
                        return 301 /index.php$request_uri;
                      }
                      try_files $uri $uri/ =404;
                    '';
                  };
                  "~ ^/(?:build|tests|config|lib|3rdparty|templates|data)(?:$|/)" = {
                    priority = 450;
                    extraConfig = ''
                      return 404;
                    '';
                  };
                  "~ ^/(?:\\.|autotest|occ|issue|indie|db_|console)" = {
                    priority = 450;
                    extraConfig = ''
                      return 404;
                    '';
                  };
                  "~ \\.php(?:$|/)" = {
                    priority = 500;
                    extraConfig = ''
                      rewrite ^/(?!index|remote|public|cron|core\/ajax\/update|status|ocs\/v[12]|updater\/.+|ocs-provider\/.+|.+\/richdocumentscode(_arm64)?\/proxy) /index.php$request_uri;
                      include ${config.services.nginx.package}/conf/fastcgi.conf;
                      fastcgi_split_path_info ^(.+?\.php)(\\/.*)$;
                      set $path_info $fastcgi_path_info;
                      try_files $fastcgi_script_name =404;
                      fastcgi_param PATH_INFO $path_info;
                      fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
                      fastcgi_param HTTPS on;
                      fastcgi_param modHeadersAvailable true;
                      fastcgi_param front_controller_active true;
                      fastcgi_pass nextcloud:${toString fpmPort};
                      fastcgi_intercept_errors on;
                      fastcgi_request_buffering off;
                      fastcgi_read_timeout 120s;
                    '';
                  };
                  "~ \\.(?:css|js|mjs|svg|gif|ico|jpg|jpeg|png|webp|wasm|tflite|map|html|ttf|bcmap|mp4|webm|ogg|flac)$".extraConfig =
                    ''
                      try_files $uri /index.php$request_uri;
                      expires 6M;
                      access_log off;
                      location ~ \.mjs$ {
                        default_type text/javascript;
                      }
                      location ~ \.wasm$ {
                        default_type application/wasm;
                      }
                    '';
                  "~ ^\\/(?:updater|ocs-provider)(?:$|\\/)".extraConfig = ''
                    try_files $uri/ =404;
                    index index.php;
                  '';
                  "/remote" = {
                    priority = 1500;
                    extraConfig = ''
                      return 301 /remote.php$request_uri;
                    '';
                  };
                  "/" = {
                    priority = 1600;
                    extraConfig = ''
                      try_files $uri $uri/ /index.php$request_uri;
                    '';
                  };
                };
                extraConfig = ''
                  index index.php index.html /index.php$request_uri;
                  add_header X-Content-Type-Options nosniff;
                  add_header X-Robots-Tag "noindex, nofollow";
                  add_header X-Permitted-Cross-Domain-Policies none;
                  add_header X-Frame-Options sameorigin;
                  add_header Referrer-Policy no-referrer;
                  client_max_body_size 512M;
                  fastcgi_buffers 64 4K;
                  fastcgi_hide_header X-Powered-By;
                  fastcgi_hide_header Referrer-Policy;
                  fastcgi_hide_header X-Content-Type-Options;
                  fastcgi_hide_header X-Frame-Options;
                  fastcgi_hide_header X-Permitted-Cross-Domain-Policies;
                  fastcgi_hide_header X-Robots-Tag;
                '';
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
            services.redis.servers.nextcloud = {
              bind = null;
              settings.protected-mode = "no";
            };
          };
          resources.reverse-proxy.nixosConfig = proxyConfig;
        };
        nixos = {
          enable = true;
          vm.memorySize = 2048;
          nixosConfig = {
            imports = [ proxyConfig ];
            services.postgresql.authentication = ''
              host all all 127.0.0.1/32 trust
              host all all ::1/128 trust
            '';
          };
        };
      };
    };

    # The container images need more than the default disk size.
    test.services.nixosConfig.virtualisation = {
      memorySize = 2048;
      diskSize = lib.mkForce 10240;
    };
    test.services.script = ''
      # Through the reverse proxy, with a self-signed certificate
      curl="curl --insecure --retry 60 --retry-max-time 600 --retry-all-errors --fail --silent --show-error"
      base=https://localhost
      # In containers, the public address has the forwarded port.
      if command -v podman >/dev/null; then
        base=${nextcloudUrl}
      fi

      $curl $base/status.php | grep '"installed":true' >/dev/null

      # Log in on the web interface as the administrator. Nextcloud refuses a
      # login request that has no trusted `Origin` header.
      jar=$(mktemp)
      $curl --cookie-jar "$jar" --output /dev/null $base/login
      token=$($curl --cookie "$jar" --cookie-jar "$jar" $base/csrftoken \
        | grep -o '"token":"[^"]*"' | sed 's/.*:"//; s/"$//; s|\\/|/|g')
      location=$($curl --cookie "$jar" --cookie-jar "$jar" --output /dev/null --write-out "%{redirect_url}" \
        -H "Origin: $base" $base/login \
        --data-urlencode user=${lib.escapeShellArg adminUser} \
        --data-urlencode password=${lib.escapeShellArg adminPassword} \
        --data-urlencode requesttoken="$token")
      echo "Login redirect: $location"
      case "$location" in
        *login*|"") echo "Login failed"; exit 1 ;;
        # The redirects use the public address.
        "$base"/*) ;;
        *) echo "Unexpected address"; exit 1 ;;
      esac
      $curl --cookie "$jar" -H "OCS-APIRequest: true" "$base/ocs/v2.php/cloud/user?format=json" \
        | grep '"id":"${adminUser}"' >/dev/null

      # Upload a file over WebDAV, then download it.
      # The file is larger than the default limit of the proxy.
      dav=$base/remote.php/dav/files/${adminUser}
      auth=${lib.escapeShellArg "${adminUser}:${adminPassword}"}
      dir=$(mktemp -d)
      head -c 12000000 /dev/urandom > "$dir/upload.bin"
      $curl -u "$auth" -T "$dir/upload.bin" $dav/test.bin
      $curl -u "$auth" $dav/test.bin > "$dir/download.bin"
      cmp "$dir/upload.bin" "$dir/download.bin"
    '';
  };
}
