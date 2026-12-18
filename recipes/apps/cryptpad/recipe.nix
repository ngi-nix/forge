{
  forge-lib,
  config,
  lib,
  pkgs,
  ...
}:
let
  app = config.apps.cryptpad;
  stateDir = "/var/lib/cryptpad";

  inherit (app.parameters)
    webPort
    sandboxPort
    ;

  inherit (app.services) reverseProxy;
  usageSnippets = forge-lib.snippets.usage app;

  # CryptPad is served by the reverse proxy.
  # The sandbox is served on the same domain, on a different port, thus it is a different origin.
  cryptpadUrl = reverseProxy.localUrl;
  sandboxUrlOn = domain: "https://${domain}:${toString sandboxPort}";
  sandboxUrl = sandboxUrlOn "localhost";

  # Encrypted files can be large. This is the limit of the CryptPad example configuration.
  # Send uploads to CryptPad directly, without a copy in the proxy.
  proxyConfig =
    { config, ... }:
    {
      services.nginx.virtualHosts.${config.forge.apps.cryptpad.reverseProxy.domain}.extraConfig = ''
        client_max_body_size 150m;
        proxy_request_buffering off;
      '';
    };

  cryptpad = pkgs.pkgsOriginal.cryptpad;

  # The CryptPad configuration file is a JavaScript file that exports a JSON value.
  # The NixOS module `services.cryptpad` makes a similar file. Most of these values are its defaults.
  configFile = pkgs.writeText "cryptpad-config.js" ''
    module.exports = ${
      builtins.toJSON {
        # Listen on all addresses, so that forwarded ports and other containers can reach the service.
        httpAddress = "0.0.0.0";
        httpPort = webPort;
        # Internal port. The web server sends the WebSocket requests to it.
        websocketPort = 3003;
        logToStdout = true;
        logLevel = "info";
        # Disable telemetry.
        blockDailyCheck = true;
      }
    };
    // The origins must be the URLs that the web browser uses.
    module.exports.httpUnsafeOrigin = process.env.PUBLIC_URL;
    module.exports.httpSafeOrigin = process.env.SANDBOX_URL;
  '';
in
{
  pkgs.cryptpad = {
    build.builders.identity = {
      enable = true;
      derivation = cryptpad;
    };
  };

  apps.cryptpad = {
    displayName = "CryptPad";
    description = "End-to-end encrypted collaboration suite.";
    longDescription = ''
      CryptPad is a collaboration suite with rich text documents, spreadsheets, presentations, forms, a whiteboard, a kanban board and a drive.
      The web browser encrypts all documents before it sends them to the server, thus the server cannot read them.
      Users can work without an account, or register an account to keep their documents in a drive.
    '';
    usage = ''
      The web interface is available on [${cryptpadUrl}](${cryptpadUrl}).

      ${usageSnippets.self-signed-certificate}

      CryptPad uses a second origin as a sandbox: [${sandboxUrl}](${sandboxUrl}). The web browser must be able to reach it.
      With a self-signed certificate, open this address one time too and accept the certificate. Otherwise, CryptPad does not load the documents.

      You can use CryptPad without an account, or you can register a new account in the web interface.

      To make the first administrator account, open the installation link from the log of the `cryptpad` service component (`journalctl -u cryptpad` in the NixOS runtime).

      Use exactly these addresses in the web browser. CryptPad does not open documents from a different address, for example `127.0.0.1` in place of `localhost`, or a different port.

      In NixOS deployments, the sandbox uses the domain and the certificate of the reverse proxy, on port `${toString sandboxPort}`. Make sure that web browsers can connect to this port.
    '';

    categories = with forge-lib.categories; [ Office ];

    icon = ./icon.svg;

    parameters = {
      webPort = {
        value = 3000;
        description = "Internal port of the CryptPad web interface, served by the reverse proxy.";
      };
      sandboxPort = {
        value = 3001;
        description = "HTTPS port of the CryptPad sandbox origin. It must be 1024 or higher.";
      };
    };

    links = {
      website = "https://cryptpad.org";
      source = "https://github.com/cryptpad/cryptpad";
      docs = "https://docs.cryptpad.org";
    };

    ngi.grants = {
      Commons = [
        "CryptPad-Notes"
        "Cryptpad-scaling"
      ];
      Entrust = [ "CryptPad-Blueprints" ];
      Review = [
        "Cryptpad"
        "CryptPad-Auth"
        "Cryptpad-Communities"
        "Cryptpad-Directory"
        "CryptPadForms"
        "CryptPad-QA"
        "CryptPad-WCAG"
      ];
    };

    services = {
      components.cryptpad = {
        process = {
          # The `cryptpad` executable makes links to the source directories in the working directory.
          # It also makes the `customize` directory there. The working directory is `stateDir`.
          command = cryptpad;
          environment = {
            CRYPTPAD_CONFIG = "${configFile}";
            PUBLIC_URL = reverseProxy.publicUrl;
            SANDBOX_URL = sandboxUrlOn reverseProxy.publicDomain;
            HOME = stateDir;
          };
          inherit stateDir;
        };
        endpoints.web = {
          port = webPort;
          proxy.path = "/";
        };
        healthcheck = {
          enable = true;
          test = [
            "${lib.getExe pkgs.curl}"
            "-fs"
            "http://localhost:${toString webPort}/api/config"
          ];
          interval = "3s";
          timeout = "3s";
          startPeriod = "5s";
          retries = 60;
          packages = [ pkgs.curl ];
        };
      };

      # CryptPad does not listen on a sandbox port when `httpSafeOrigin` is set.
      # Nginx sends the requests for the sandbox origin to the CryptPad server.
      # The sandbox needs HTTPS, because web browsers block HTTP content in HTTPS pages.
      # The runtimes set the certificate.
      resources.sandbox-proxy = {
        role = "frontend";
        endpoints.sandbox.port = sandboxPort;
        nixosConfig = {
          services.nginx = {
            enable = true;
            virtualHosts.cryptpad-sandbox = {
              onlySSL = true;
              listen = [
                {
                  addr = "0.0.0.0";
                  port = sandboxPort;
                  ssl = true;
                }
              ];
              locations."/" = {
                proxyPass = "http://cryptpad:${toString webPort}";
                proxyWebsockets = true;
                extraConfig = ''
                  client_max_body_size 150m;
                '';
              };
            };
          };
        };
      };

      runtimes = {
        container = {
          enable = true;
          resources.reverse-proxy.nixosConfig = proxyConfig;
          # The sandbox has its own container, thus it has its own self-signed certificate.
          # Do not order a certificate, as in the container of the reverse proxy.
          resources.sandbox-proxy.nixosConfig = {
            services.nginx.virtualHosts.cryptpad-sandbox = {
              serverName = "localhost";
              enableACME = true;
            };
            security.acme.acceptTerms = true;
            systemd.services.acme-order-renew-localhost.enable = false;
            systemd.timers.acme-renew-localhost.enable = false;
          };
        };
        nixos = {
          enable = true;
          nixosConfig =
            { config, ... }:
            {
              imports = [ proxyConfig ];
              # The sandbox uses the certificate of the reverse proxy.
              services.nginx.virtualHosts.cryptpad-sandbox.useACMEHost =
                config.forge.apps.cryptpad.reverseProxy.domain;
            };
        };
      };
    };

    # The container image is large (approximately 2 GiB).
    # The default disk of the test VM does not have sufficient space to load it.
    test.services.nixosConfig.virtualisation.diskSize = lib.mkForce 16384;

    test.services.script = ''
      # Through the reverse proxy, with a self-signed certificate
      curl="curl --insecure --fail --silent --retry 10 --retry-max-time 120 --retry-all-errors"

      url=https://localhost
      # In containers, the public address has the forwarded port.
      if command -v podman >/dev/null; then
        url=${cryptpadUrl}
      fi

      # The web interface and the sandbox respond.
      $curl $url | grep -i "cryptpad" >/dev/null
      $curl ${sandboxUrl}/sheet/inner.html | grep -i "cryptpad" >/dev/null

      # The server tells the web browser the configured origins.
      config=$($curl $url/api/config)
      echo "$config" | grep "\"httpUnsafeOrigin\": *\"$url\"" >/dev/null
      echo "$config" | grep ${lib.escapeShellArg sandboxUrl} >/dev/null

      # The web server sends WebSocket requests to the internal WebSocket server.
      # The connection stays open after the upgrade, thus curl stops at the time limit.
      response=$(curl --insecure --http1.1 --silent --include --max-time 5 \
        --header "Connection: Upgrade" \
        --header "Upgrade: websocket" \
        --header "Sec-WebSocket-Version: 13" \
        --header "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" \
        $url/cryptpad_websocket | tr -d '\0' || true)
      echo "$response" | grep "101 Switching Protocols" >/dev/null
    '';
  };
}
