{
  forge-lib,
  config,
  pkgs,
  lib,
  ...
}:
let
  app = config.apps.forgejo;
  component = app.services.components.forgejo;
  endpoints = component.endpoints;
  stateDir = component.process.stateDir;
  customDir = "${stateDir}/custom";

  inherit (app.parameters)
    httpPort
    sshPort
    adminUser
    ;

  # The default password of the administrator (in containers, in the NixOS VM and in tests).
  adminPassword = component.secrets.admin-password.value;

  inherit (app.services) reverseProxy;
  usageSnippets = forge-lib.snippets.usage app;

  # Forgejo is served by the reverse proxy.
  forgejoUrl = reverseProxy.localUrl;

  # Git pushes, LFS objects and packages can be large. Forgejo has its own limits.
  # Send uploads to Forgejo directly, without a copy in the proxy.
  proxyConfig =
    { config, ... }:
    {
      services.nginx.virtualHosts.${config.forge.apps.forgejo.reverseProxy.domain}.extraConfig = ''
        client_max_body_size 0;
        proxy_request_buffering off;
      '';
    };

  forgejo = pkgs.pkgsOriginal.forgejo;
  forgejoExe = lib.getExe forgejo;

  # The `__<secret>__` placeholders get the secrets when the service starts.
  settings = {
    DEFAULT = {
      RUN_MODE = "prod";
      WORK_PATH = stateDir;
    };
    database = {
      DB_TYPE = "sqlite3";
      PATH = "${stateDir}/data/forgejo.db";
    };
    repository.ROOT = "${stateDir}/repositories";
    server = {
      DOMAIN = reverseProxy.publicDomain;
      HTTP_PORT = httpPort;
      ROOT_URL = "${reverseProxy.publicUrl}/";
      # Use the SSH server of Forgejo, not OpenSSH.
      START_SSH_SERVER = true;
      SSH_DOMAIN = reverseProxy.publicDomain;
      SSH_LISTEN_PORT = sshPort;
      # Port in the clone URLs.
      SSH_PORT = endpoints.ssh.forwardedPort;
      BUILTIN_SSH_SERVER_USER = "git";
    };
    session = {
      COOKIE_NAME = "session";
      COOKIE_SECURE = true;
    };
    security = {
      INSTALL_LOCK = true;
      SECRET_KEY = "__secret-key__";
      INTERNAL_TOKEN = "__internal-token__";
      # Use the address of the client from the reverse proxy.
      REVERSE_PROXY_LIMIT = 1;
      REVERSE_PROXY_TRUSTED_PROXIES = "127.0.0.0/8,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,::1/128,fc00::/7";
    };
    oauth2.JWT_SECRET = "__jwt-secret__";
    service.DISABLE_REGISTRATION = true;
  };
in
{
  pkgs.forgejo = {
    build.builders.identity = {
      enable = true;
      derivation = forgejo;
    };
  };

  apps.forgejo = {
    displayName = "Forgejo";
    description = "Self-hosted software forge.";
    longDescription = ''
      Forgejo is a software forge. It hosts Git repositories and gives code review, issue tracking, wikis, package registries and CI with Forgejo Actions.
      Forgejo is a community fork of Gitea.
    '';
    usage = ''
      The web interface is available on [${forgejoUrl}](${forgejoUrl}).
      Log in with the user `${adminUser}` and the password `${adminPassword}`. This user is an administrator.

      ${usageSnippets.self-signed-certificate}

      Git over SSH is available on the port `${toString endpoints.ssh.forwardedPort}`.
      Add your SSH public key in the user settings, then clone a repository:

      ```bash
      git clone ssh://git@localhost:${toString endpoints.ssh.forwardedPort}/${adminUser}/<repository>.git
      ```
    '';

    categories = with forge-lib.categories; [ Development ];

    icon = ./icon.svg;

    parameters = {
      httpPort = {
        value = 3000;
        description = "Internal port of the web interface and HTTP Git access, served by the reverse proxy.";
      };
      sshPort = {
        value = 2222;
        description = "Port of the SSH server for Git access.";
      };
      adminUser = {
        value = "demo";
        description = "Name of the administrator user. Forgejo does not accept the name `admin`.";
      };
    };

    links = {
      website = "https://forgejo.org";
      docs = "https://forgejo.org/docs/latest/";
      source = "https://codeberg.org/forgejo/forgejo";
    };

    ngi.grants = {
      Commons = [ "Forgejo-workflow" ];
      Entrust = [
        "Forgejo"
        "Federated-Forgejo"
      ];
    };

    services = {
      components.forgejo = {
        process = {
          command = forgejo;
          argv = [ "web" ];
          environment = {
            HOME = stateDir;
            FORGEJO_WORK_DIR = stateDir;
            FORGEJO_CUSTOM = customDir;
            PUBLIC_DOMAIN = reverseProxy.publicDomain;
          };
          configData."app.ini" = {
            # `builtins.toFile`, because evaluation reads the file to find the placeholders.
            source = builtins.toFile "app.ini" (lib.generators.toINI { } settings);
            path = "app.ini";
            secrets = [
              "secret-key"
              "internal-token"
              "jwt-secret"
            ];
          };
          # Forgejo reads the configuration from `$FORGEJO_CUSTOM/conf/app.ini`.
          # It must be a file that Forgejo can write.
          preStart = ''
            umask 027
            mkdir --parents ${customDir}/conf ${stateDir}/data ${stateDir}/log
            install --mode=0640 "$XDG_CONFIG_HOME/app.ini" ${customDir}/conf/app.ini

            ${forgejoExe} migrate
            ${forgejoExe} admin regenerate hooks

            # Make the administrator at the first start. Later starts do not change the user,
            # thus a password change in the web interface stays.
            # `admin user create` reads the password only from the command line. The process list
            # shows the password while the command runs, at the first start only.
            if ! ${forgejoExe} admin user list | ${lib.getExe pkgs.gnugrep} -qw ${lib.escapeShellArg adminUser}; then
              ${forgejoExe} admin user create --admin --username ${lib.escapeShellArg adminUser} \
                --password "$(< "$CREDENTIALS_DIRECTORY"/admin-password)" --email ${lib.escapeShellArg adminUser}@"$PUBLIC_DOMAIN" \
                --must-change-password=false
            fi
          '';
          # The Git hooks of Forgejo use `bash` and `coreutils`.
          packages = [
            forgejo
            pkgs.bash
            pkgs.coreutils
            pkgs.git
            pkgs.gnupg
          ];
        };
        secrets = {
          secret-key = {
            value = "insecure-default-secret-key";
            description = "Secret key of Forgejo (`SECRET_KEY`), for example for the encryption of two-factor authentication secrets.";
            generator = "${forgejoExe} generate secret SECRET_KEY";
          };
          internal-token = {
            value = "insecure-default-internal-token";
            description = "Token for the internal API of Forgejo (`INTERNAL_TOKEN`), used by the Git hooks.";
            generator = "${forgejoExe} generate secret INTERNAL_TOKEN";
          };
          jwt-secret = {
            value = "aW5zZWN1cmUtZGVmYXVsdC1qd3Qtc2VjcmV0LWtleSE"; # "insecure-default-jwt-secret-key!"
            description = "Key for the signatures of the OAuth2 access tokens (`JWT_SECRET`). Forgejo requires 32 bytes, base64url encoded without padding.";
            generator = "${forgejoExe} generate secret JWT_SECRET";
          };
          admin-password = {
            value = "demo1234";
            description = "Initial password of the administrator user. The first start sets this password. Forgejo requires at least 8 characters.";
          };
        };
        endpoints = {
          web = {
            port = httpPort;
            proxy.path = "/";
          };
          ssh = {
            port = sshPort;
            appProtocol = "ssh";
          };
        };
        healthcheck = {
          enable = true;
          test = [
            "curl"
            "-fs"
            "http://localhost:${toString httpPort}/api/healthz"
          ];
          packages = [ pkgs.curl ];
          startPeriod = "30s";
        };
      };

      runtimes = {
        container = {
          enable = true;
          resources.reverse-proxy.nixosConfig = proxyConfig;
        };
        nixos = {
          enable = true;
          nixosConfig = proxyConfig;
        };
      };
    };

    test.services = {
      packages = [
        pkgs.git
        pkgs.openssh
      ];
      script = ''
        cd "$(mktemp -d)"
        # Through the reverse proxy, with a self-signed certificate
        curl="curl --insecure --fail --silent --retry 10 --retry-max-time 120 --retry-all-errors"
        url=https://localhost
        # In containers, the public address has the forwarded port.
        if command -v podman >/dev/null; then
          url=${forgejoUrl}
        fi
        api=$url/api/v1
        auth=${lib.escapeShellArg "${adminUser}:${adminPassword}"}

        # The web interface responds and the administrator can log in.
        $curl $url/user/login | grep -i "forgejo" >/dev/null
        $curl --user "$auth" $api/user | grep '"login":"${adminUser}"' >/dev/null

        # Make a repository and clone it over SSH.
        ssh-keygen -t ed25519 -N "" -f ./id_ed25519
        $curl --user "$auth" -H "Content-Type: application/json" \
          -d "{\"title\": \"test\", \"key\": \"$(cat ./id_ed25519.pub)\"}" $api/user/keys >/dev/null
        $curl --user "$auth" -H "Content-Type: application/json" \
          -d '{"name": "test", "auto_init": true}' $api/user/repos >/dev/null
        GIT_SSH_COMMAND="ssh -i ./id_ed25519 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null" \
          git clone ssh://git@localhost:${toString sshPort}/${adminUser}/test.git
        test -f test/README.md

        # Push a file over HTTPS that is larger than the nginx default limit of 10 MB.
        cd test
        head --bytes 15000000 /dev/urandom >large.bin
        git add large.bin
        git -c user.name=test -c user.email=test@localhost commit --quiet --message "Add a large file"
        git -c http.sslVerify=false push https://${adminUser}:${adminPassword}@"''${url#https://}"/${adminUser}/test.git HEAD

        # The clone URLs have the public address.
        $curl --user "$auth" $api/repos/${adminUser}/test | grep "\"clone_url\":\"$url/${adminUser}/test.git\"" >/dev/null
      '';
    };
  };
}
