{
  config,
  pkgs,
  forge-lib,
  lib,
  apps,
  ...
}:
let
  app = config.apps.mox;
  usageSnippets = forge-lib.snippets.usage app;

  # Mox is served by the reverse proxy.
  moxUrl = "https://localhost:${toString app.services.reverseProxy.endpoint.forwardedPort}";
in
{
  pkgs.mox = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.mox;
    };
  };

  apps.mox = {
    displayName = "Mox";
    description = "Modern full-featured open source secure mail server for low-maintenance self-hosted email.";
    categories = with forge-lib.categories; [ Email ];
    usage = ''
      Mox is a modern, full-featured, open source secure mail server providing
      SMTP, IMAP4, webmail, SPF/DKIM/DMARC, and more.

      ##### Administration

      If running inside a container, connect to it with:

      ```bash
      podman-compose -f result/mox/compose.yaml exec mox bash
      ```

      Log in to the admin web interface with the password
      `${app.services.components.mox.secrets.admin-password.value}`.

      ##### URLs

      * Account web interface: [${moxUrl}](${moxUrl})
      * Admin web interface: [${moxUrl}/admin/](${moxUrl}/admin/)
      * Webmail interface: [${moxUrl}/webmail/](${moxUrl}/webmail/)

      ${usageSnippets.self-signed-certificate}

      ##### Deployment

      Mox serves the web interfaces only for its `Hostname` (in `mox.conf`),
      `localhost` and IP addresses. Set the domain of the reverse proxy
      (`forge.apps.mox.reverseProxy.domain`) to the `Hostname` of Mox.

    '';
    maintainers = with lib.maintainers; [
      ngi-team
    ];

    icon = ./icon.svg;

    links = {
      website = "https://www.xmox.nl/";
      docs = "https://www.xmox.nl/install/";
      source = "https://github.com/mjl-/mox";
    };

    ngi.grants = {
      Core = [
        "Mox-Automation"
      ];
      Entrust = [
        "Mox"
      ];
      Review = [
        "Mox-API"
      ];
    };

    parameters = {
      accountPort = {
        value = 8080;
        description = "Internal port of the Mox account web interface, served by the reverse proxy.";
      };
      adminPort = {
        value = 8081;
        description = "Internal port of the Mox admin web interface, served by the reverse proxy.";
      };
      webmailPort = {
        value = 8082;
        description = "Internal port of the Mox webmail interface, served by the reverse proxy.";
      };
    };

    services = {
      components.mox = {
        process = {
          configData."mox.conf" = {
            source = ./mox.conf;
            path = "mox.conf";
            parameters = [
              "accountPort"
              "adminPort"
              "webmailPort"
            ];
          };

          configData."domains.conf" = {
            source = ./domains.conf;
            path = "domains.conf";
          };

          command = pkgs.mox;

          argv = [
            "-config"
            "$XDG_CONFIG_HOME/mox.conf"
            "serve"
          ];

          # Set the admin password on each start. Mox writes it next to its config,
          # and reads it as the `mox` user.
          preStart = ''
            mox -config "$XDG_CONFIG_HOME/mox.conf" setadminpassword < "$CREDENTIALS_DIRECTORY/admin-password"
            chown mox "$XDG_CONFIG_HOME/adminpasswd"
          '';

          packages = [
            pkgs.coreutils # `chown` in `preStart`
            pkgs.mox
          ];

          user = "root";
        };

        secrets.admin-password = {
          value = "adminpassword";
          description = "Password of the admin web interface.";
        };

        endpoints = {
          account = {
            port = app.parameters.accountPort;
            proxy.path = "/";
          };
          admin = {
            port = app.parameters.adminPort;
            proxy.path = "/admin/";
          };
          webmail = {
            port = app.parameters.webmailPort;
            proxy.path = "/webmail/";
          };
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.mox = {
            setup = ''
              # Create Mox keys and data files
              if ! [ -d /var/lib/mox/config ]; then
                mkdir -p /var/lib/mox/config && cd /var/lib/mox

                # Generate DKIM keys
                mkdir -p config/dkim
                ${lib.getExe' pkgs.mox "mox"} dkim genrsa > config/dkim/dkima.rsa2048.privatekey.pkcs8.pem
                ${lib.getExe' pkgs.mox "mox"} dkim genrsa > config/dkim/dkimb.rsa2048.privatekey.pkcs8.pem

                # Create data directory
                mkdir data
                chown mox:mox data
              fi
            '';
            packages = [
              pkgs.bash # required for entering the container
              pkgs.coreutils # required by setup script
              pkgs.mox # required for admin tasks
            ];
          };
        };

        nixos = {
          enable = true;
          setup = apps.mox.services.runtimes.container.components.mox.setup;
          packages = [ pkgs.mox ];
          nixosConfig = {
            networking.enableIPv6 = false;
            # Use a public DNSSEC-validating resolver
            networking.nameservers = [ "8.8.8.8" ];
          };
        };
      };
    };

    test.services.script = ''
      # Through the reverse proxy, with a self-signed certificate
      curl="curl --insecure --retry 20 --retry-max-time 120 --retry-all-errors"

      $curl --location https://localhost/ | grep "Mox Account"
      $curl --location https://localhost/admin/ | grep "Mox Admin"
      $curl --location https://localhost/webmail/ | grep "Mox Webmail"
    '';
  };
}
