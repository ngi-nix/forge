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
    hostname
    adminUser
    ;

  # The default password of the administrator (in containers, in the NixOS VM and in tests).
  adminPassword = component.secrets.admin-password.value;

  # An empty `publicUrl` parameter gives an address with the host name and the forwarded port.
  # Thus a changed `hostname` or `httpPort` parameter also changes the address.
  publicUrl =
    if app.parameters.publicUrl == "" then
      "http://${hostname}:${toString endpoints.web.forwardedPort}/"
    else
      app.parameters.publicUrl;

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
      DOMAIN = hostname;
      HTTP_PORT = httpPort;
      ROOT_URL = publicUrl;
      # Use the SSH server of Forgejo, not OpenSSH.
      START_SSH_SERVER = true;
      SSH_DOMAIN = hostname;
      SSH_LISTEN_PORT = sshPort;
      # Port in the clone URLs.
      SSH_PORT = endpoints.ssh.forwardedPort;
      BUILTIN_SSH_SERVER_USER = "git";
    };
    session.COOKIE_NAME = "session";
    security = {
      INSTALL_LOCK = true;
      SECRET_KEY = "__secret-key__";
      INTERNAL_TOKEN = "__internal-token__";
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
      The web interface is available on [${publicUrl}](${publicUrl}).
      Log in with the user `${adminUser}` and the password `${adminPassword}`. This user is an administrator.

      Git over SSH is available on the port `${toString endpoints.ssh.forwardedPort}`.
      Add your SSH public key in the user settings, then clone a repository:

      ```bash
      git clone ssh://git@${hostname}:${toString endpoints.ssh.forwardedPort}/${adminUser}/<repository>.git
      ```

      Before you use Forgejo in production, change the `hostname` and `publicUrl` parameters and configure TLS, for example with a reverse proxy.
    '';

    categories = with forge-lib.categories; [ Development ];

    icon = ./icon.svg;

    parameters = {
      httpPort = {
        value = 3000;
        description = "Port of the web interface and HTTP Git access.";
      };
      sshPort = {
        value = 2222;
        description = "Port of the SSH server for Git access.";
      };
      hostname = {
        value = "localhost";
        description = "Host name of the server. Forgejo uses it in the SSH clone URLs.";
      };
      publicUrl = {
        value = "";
        description = "Public address of the web interface, for example the address of a reverse proxy. Forgejo uses it in links and HTTP clone URLs. If empty, it is `http://` with the host name and the port of the web interface.";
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
                --password "$(< "$CREDENTIALS_DIRECTORY"/admin-password)" --email ${lib.escapeShellArg "${adminUser}@${hostname}"} \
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
          web.port = httpPort;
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
        container.enable = true;
        nixos.enable = true;
      };
    };

    test.services = {
      packages = [
        pkgs.git
        pkgs.openssh
      ];
      script = ''
        cd "$(mktemp -d)"
        curl="curl --fail --silent --retry 10 --retry-max-time 120 --retry-all-errors"
        api=localhost:${toString httpPort}/api/v1
        auth=${lib.escapeShellArg "${adminUser}:${adminPassword}"}

        # The web interface responds and the administrator can log in.
        $curl localhost:${toString httpPort}/user/login | grep -i "forgejo" >/dev/null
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
      '';
    };
  };
}
