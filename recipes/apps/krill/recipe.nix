{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.krill;

  # Krill is served by the reverse proxy.
  krillUrl = app.services.reverseProxy.localUrl;

  unixSocket = "/var/lib/krill/krill.sock";

  usageSnippets = forge-lib.snippets.usage app;

  # The default value of the admin token (in containers, in the NixOS VM and in tests).
  adminToken = app.services.components.krill.secrets.admin-token.value;
in
{
  pkgs.krill = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.krill;
    };
  };

  apps.krill = {
    displayName = "Krill";
    description = "RPKI Certificate Authority and Publication Server.";
    longDescription = ''
      Krill is a Resource Public Key Infrastructure
      [(RPKI)](https://en.wikipedia.org/wiki/Resource_Public_Key_Infrastructure)
      daemon, featuring a Certificate Authority (CA) and Publication Server. It
      allows operators to create Route Origin Authorizations (ROAs) for their IP
      address space.
    '';
    usage = ''
      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      #### Web Interface

      Open the [web interface](${krillUrl}) and log in with the
      admin token, which by default is set to `${adminToken}`.
      ${usageSnippets.self-signed-certificate}

      #### Create Certificate Authority

      Enter the running container

      ```bash
      podman exec -it krill_krill_1 bash
      ```

      or log in to the NixOS VM (the console logs in automatically as root),
      then use `krillc` to manage Certificate Authorities

      ```bash
      export KRILL_CLI_SERVER="unix://${unixSocket}"
      export KRILL_CLI_TOKEN="${adminToken}"
      krillc info
      krillc add --ca example-ca
      krillc list
      ```

      For more information, see
      [Get started instrucitons](https://krill.docs.nlnetlabs.nl/en/stable/get-started.html).
    '';

    links = {
      website = "https://www.nlnetlabs.nl/projects/routing/krill";
      docs = "https://krill.docs.nlnetlabs.nl";
      source = "https://github.com/NLnetLabs/krill";
    };

    ngi.grants = {
      Entrust = [
        "Krill-BGP"
        "Krill-kvx"
      ];
    };

    icon = ./icon.svg;

    parameters = {
      port = {
        value = 3000;
        description = "Internal port of the Krill web interface and API, served by the reverse proxy.";
      };
    };

    services = {
      components.krill = {
        process.configData."krill.conf" = {
          source = ./krill.conf;
          path = "krill.conf";
          parameters = [ "port" ];
          format = "toml";
        };
        process.references.configFile = "https://krill.docs.nlnetlabs.nl/en/stable/config.html";
        process.command = lib.getExe' pkgs.krill "krill";
        process.usageSpec = lib.importJSON ./krill.usage.json;
        process.argv = [
          "--config"
          "$XDG_CONFIG_HOME/krill.conf"
        ];
        process.environment = {
          # Required for downloading BGP announcements (RISwhois)
          SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
        };
        secrets.admin-token = {
          value = "krill";
          description = "Admin token for the web interface and the API.";
          environment = "KRILL_ADMIN_TOKEN";
        };
        endpoints = {
          web = {
            port = app.parameters.port;
            appProtocol = "https";
            proxy.path = "/";
          };
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.krill.packages = [
            pkgs.bash # required for entering the container
            pkgs.coreutils
            pkgs.krill # required for krillc
          ];
        };

        nixos = {
          enable = true;
          packages = [
            pkgs.krill # required for krillc
          ];
        };
      };
    };

    test.services = {
      packages = [ pkgs.krill ];
      script = ''
        # Through the reverse proxy, with a self-signed certificate
        curl --insecure -f --retry 10 --retry-max-time 120 --retry-all-errors \
          https://localhost/health

        # The Unix socket is not reachable from the host in the container runtime
        export KRILL_CLI_SERVER="https://localhost/"
        export KRILL_CLI_TOKEN="${adminToken}"
        krillc add --ca test-ca
        krillc list | grep test-ca
      '';
    };
  };
}
