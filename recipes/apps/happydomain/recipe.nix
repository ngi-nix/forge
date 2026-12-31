{
  config,
  forge-lib,
  pkgs,
  ...
}:

let
  app = config.apps.happydomain;
  usageSnippets = forge-lib.snippets.usage app;
  happydomainUrl = app.services.reverseProxy.localUrl;
  stateDir = app.services.components.happydomain.process.stateDir;
in
{
  apps.happydomain = {
    displayName = "happyDomain";
    description = "Web interface and API for easy DNS domain management across hosting providers.";
    categories = with forge-lib.categories; [
      Network
      System
    ];
    longDescription = ''
      happyDomain is a self-hostable web interface that unifies DNS domain and
      zone management across hosting providers and self-hosted DNS servers,
      groups records into logical services, previews every change as a diff with
      history and rollback, and runs continuous health and configuration checks.
    '';
    usage = ''
      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      ${usageSnippets.self-signed-certificate}

      Open [${happydomainUrl}](${happydomainUrl}) in your browser, create an
      account, and log in to connect your DNS providers or configure zones.

      Email verification is disabled by default (`HAPPYDOMAIN_NO_MAIL=1`) so
      newly registered accounts can log in immediately without an SMTP server.
      Configure SMTP environment variables or set `HAPPYDOMAIN_NO_AUTH=1` for
      trusted single-user evaluation.

      ${usageSnippets.see-docs}
    '';

    links = {
      website = "https://www.happydomain.org/";
      docs = "https://help.happydomain.org/";
      source = "https://framagit.org/happyDomain/happyDomain";
    };

    ngi.grants = {
      Core = [
        "happyDomain"
      ];
    };

    icon = ./icon.svg;

    parameters = {
      port = {
        value = 8081;
        description = "Internal port of the happyDomain web server, served by the reverse proxy.";
      };
    };

    services = {
      components.happydomain = {
        process.command = pkgs.happydomain;
        process.environment = {
          HAPPYDOMAIN_BIND = ":${toString app.parameters.port}";
          HAPPYDOMAIN_ADMIN_BIND = "${stateDir}/happydomain.sock";
          HAPPYDOMAIN_LEVELDB_PATH = "${stateDir}/happydomain.db";
          HAPPYDOMAIN_EXTERNALURL = happydomainUrl;
          HAPPYDOMAIN_NO_MAIL = "1";
          DO_NOT_TRACK = "1";
        };

        secrets.jwt-secret-key = {
          value = "aW5zZWN1cmUtZGVmYXVsdC1qd3Qtc2VjcmV0LWtleQ==";
          description = "Base64-encoded secret key for signing JWT authentication tokens.";
          environment = "HAPPYDOMAIN_JWT_SECRET_KEY";
          generator = "${pkgs.openssl}/bin/openssl rand -base64 32";
        };

        healthcheck = {
          enable = true;
          test = [
            "curl"
            "-fsS"
            "http://happydomain:${toString app.parameters.port}/api/version"
          ];
          packages = [ pkgs.curl ];
          interval = "3s";
          timeout = "3s";
          startPeriod = "10s";
          retries = 10;
        };

        endpoints = {
          web = {
            port = app.parameters.port;
            proxy.path = "/";
          };
        };
      };

      runtimes.container = {
        enable = true;
        components.happydomain = {
          packages = [
            pkgs.bash
            pkgs.coreutils
            pkgs.happydomain
          ];
        };
      };

      runtimes.nixos = {
        enable = true;
        packages = [
          pkgs.happydomain
        ];
      };
    };

    test.services = {
      packages = [ pkgs.curl ];
      script = ''
        curl="curl --insecure --retry 10 --retry-max-time 60 --retry-all-errors"

        $curl -fsS https://localhost/ -o index.html
        grep -qi "happyDomain" index.html

        $curl -fsS https://localhost/api/version -o version.json
        grep -q "0.8.0-rc2" version.json

        $curl -fsS -X POST https://localhost/api/users \
          -H "Content-Type: application/json" \
          -d '{"email":"alice@example.org","password":"TestPassword123!"}'

        $curl -fsS -c cookies.txt -X POST https://localhost/api/auth \
          -H "Content-Type: application/json" \
          -d '{"email":"alice@example.org","password":"TestPassword123!"}'

        $curl -fsS -b cookies.txt https://localhost/api/auth | grep -q "alice@example.org"
      '';
    };
  };
}
