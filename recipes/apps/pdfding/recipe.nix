{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.pdfding;
  usageSnippets = forge-lib.snippets.usage app;

  # PdfDing is served by the reverse proxy.
  pdfdingUrl = app.services.reverseProxy.result.localUrl;
in
{
  pkgs.pdfding = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.pdfding;
    };
  };

  apps.pdfding = {
    displayName = "PdfDing";
    description = "Self-hosted PDF manager, viewer and editor.";
    categories = with forge-lib.categories; [ Office ];
    longDescription = ''
      PdfDing is a self-hosted PDF manager, viewer and editor offering a seamless
      user experience across multiple devices.
    '';
    usage = ''
      First, launch the app [in a container](app/${app.name}#run-container) (requires Podman) or [in a NixOS VM](app/${app.name}#run-nixos).

      ##### Initial Setup

      Create an admin account (with an email required eg. `admin@localhost`):

      - In container:

        ```bash
        podman exec -it pdfding_pdfding_1 pdfding-manage createsuperuser
        ```

      - In NixOS VM (logged in as root):

        ```bash
        pdfding-manage createsuperuser
        ```

      ##### Web Interface

      Open the [web interface](${pdfdingUrl}) and log in using the account created in the previous step.
      ${usageSnippets.self-signed-certificate}
    '';

    links = {
      website = "https://pdfding.com";
      docs = "https://docs.pdfding.com";
      source = "https://codeberg.org/mrmn/PdfDing";
    };

    ngi.grants = {
      Commons = [
        "PdfDing"
      ];
    };

    parameters = {
      port = {
        value = 8080;
        description = "Internal port of the PdfDing web interface, served by the reverse proxy.";
      };
    };

    services = {
      components.pdfding = {
        process = {
          command = pkgs.writeShellScriptBin "pdfding" ''
            mkdir -p /var/lib/pdfding/{db,media}

            # Allowed hosts, and trusted origins (with `https://`) of the requests
            # from the reverse proxy
            export HOST_NAME="localhost,127.0.0.1,0.0.0.0,pdfding,''${PUBLIC_URL#https://}"

            ${pkgs.pdfding}/bin/pdfding-manage migrate
            ${pkgs.pdfding}/bin/pdfding-manage clean_up
            exec ${pkgs.pdfding}/bin/pdfding-start "$@"
          '';
          environment = {
            HOST_IP = "0.0.0.0";
            HOST_PORT = app.parameters.port;
            PUBLIC_URL = app.services.reverseProxy.result.publicUrl;
            DATA_DIR = "/var/lib/pdfding";
          };
          packages = [
            pkgs.coreutils
            pkgs.pdfding
          ];
        };

        secrets.secret-key.request = {
          value = "insecure-default-key-change-in-production";
          description = "Secret key for signing sessions and tokens.";
          environment = "SECRET_KEY";
        };

        endpoints = {
          web = {
            port = app.parameters.port;
            proxy.request.path = "/";
          };
        };

        healthcheck = {
          enable = true;
          test = [
            "curl"
            "-fs"
            "http://localhost:${toString app.parameters.port}/accountlogin/"
          ];
          packages = [ pkgs.curl ];
          interval = "3s";
          timeout = "3s";
          startPeriod = "10s";
          retries = 30;
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.pdfding.packages = [
            pkgs.bash
            pkgs.coreutils
            pkgs.pdfding
          ];
        };

        nixos = {
          enable = true;
          packages = [
            pkgs.pdfding
          ];
        };
      };
    };

    test.services = {
      packages = [
        pkgs.curl
        pkgs.pdfding
      ];
      script = ''
        # Through the reverse proxy, with a self-signed certificate
        curl="curl --insecure --retry 10 --retry-max-time 120 --retry-all-errors"

        $curl -fsL https://localhost | grep "<title>PdfDing</title>"
        $curl -fs https://localhost/accountlogin/ | grep "PdfDing"

        # A login from the browser passes the CSRF check (and fails on the password)
        cookies=$(mktemp)
        csrfToken=$($curl -fs --cookie-jar "$cookies" https://localhost/accountlogin/ \
          | grep -o 'name="csrfmiddlewaretoken" value="[^"]*"' | cut -d'"' -f4)
        $curl -fs --cookie "$cookies" --header "Origin: https://localhost" \
          --data-urlencode "csrfmiddlewaretoken=$csrfToken" \
          --data-urlencode "login=admin@localhost" --data-urlencode "password=wrong" \
          https://localhost/accountlogin/ | grep "PdfDing"
      '';
    };
  };
}
