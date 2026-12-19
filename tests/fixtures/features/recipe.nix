# App which uses all features of services, tested in the container and NixOS
# runtimes by its `test.services.script`. It is not a real app.
#
# - `web`: prints what it got from Forge (secrets, configuration file, public
#   URL, request path), behind the reverse proxy at `/`. It is ready late and
#   has a health check.
# - `api`: the same server behind the reverse proxy at `/api/`, with the
#   prefix stripped. It depends on `web`, and prints if `web` was ready when it
#   started: its `preStart` calls `web` and writes the result to `web-ready`
#   file in its working directory.
# - `echo`: UDP echo server.
# - `store`: Redis resource.
{
  config,
  forge-lib,
  pkgs,
  ...
}:
let
  inherit (config.apps.features.services) reverseProxy;

  # Usage: features-server <port> [<public url>]
  server = pkgs.writers.writePython3Bin "features-server" { doCheck = false; } ''
    import http.server
    import os
    import sys

    port = int(sys.argv[1])
    public_url = sys.argv[2] if len(sys.argv) > 2 else ""


    def read(path):
        try:
            with open(path) as file:
                return file.read().strip()
        except OSError:
            return "missing"


    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            credentials = os.environ.get("CREDENTIALS_DIRECTORY", "")
            config_home = os.environ.get("XDG_CONFIG_HOME", "")
            body = "\n".join([
                "path=" + self.path,
                "token=" + os.environ.get("TOKEN", "missing"),
                "file-key=" + read(credentials + "/file-key"),
                "argv-url=" + public_url,
                "env-domain=" + os.environ.get("PUBLIC_DOMAIN", "missing"),
                "setup=" + ("yes" if os.path.exists("/run/features-setup") else "no"),
                "web-ready=" + read("web-ready"),
                read(config_home + "/app.conf"),
                "",
            ]).encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)


    http.server.ThreadingHTTPServer(("", port), Handler).serve_forever()
  '';
in
{
  apps.features = {
    displayName = "Features";
    description = "Test application using all features of services.";
    categories = with forge-lib.categories; [ Development ];

    parameters.greeting = {
      value = "hello";
      description = "Greeting in configuration file.";
    };

    services = {
      components.web = {
        process = {
          command = server;
          argv = [
            "5000"
            reverseProxy.publicUrl
          ];
          environment.PUBLIC_DOMAIN = reverseProxy.publicDomain;
          configData."app.conf" = {
            # A file, because reading secret placeholders from `text` would need
            # import from derivation.
            source = ./app.conf;
            secrets = [ "file-key" ];
            parameters = [ "greeting" ];
            path = "app.conf";
          };
          # Resource is reachable by its name. Ready late, so `api` must wait
          # for the health check of `web`.
          preStart = ''
            until redis-cli -h store ping; do
              sleep 1
            done
            sleep 2
          '';
          packages = [
            pkgs.coreutils
            pkgs.redis
          ];
        };

        secrets = {
          token = {
            value = "default-token";
            description = "Secret in environment variable.";
            environment = "TOKEN";
          };
          file-key = {
            value = "default-file-key";
            description = "Secret in file.";
          };
        };

        healthcheck = {
          enable = true;
          test = [
            "curl"
            "-fs"
            "http://localhost:5000/"
          ];
          packages = [ pkgs.curl ];
          interval = "3s";
          timeout = "3s";
          startPeriod = "1s";
          retries = 10;
        };

        endpoints.http = {
          port = 5000;
          proxy.path = "/";
        };
      };

      components.api = {
        process = {
          command = server;
          argv = [ "5001" ];
          # Component is reachable by its name.
          preStart = ''
            if curl -fs http://web:5000/ > /dev/null; then
              echo yes
            else
              echo no
            fi > web-ready
          '';
          packages = [ pkgs.curl ];
        };
        endpoints.http = {
          port = 5001;
          proxy.path = "/api/";
          proxy.stripPrefix = true;
        };
        dependsOn = [ "web" ];
      };

      components.echo = {
        process = {
          command = pkgs.socat;
          argv = [
            "UDP4-RECVFROM:5002,fork"
            "EXEC:${pkgs.coreutils}/bin/cat"
          ];
        };
        endpoints.echo = {
          port = 5002;
          forwardedPort = 15002;
          protocol = "udp";
          appProtocol = "echo";
        };
      };

      resources.store = {
        nixosConfig.services.redis.servers."".enable = true;
        endpoints.redis = {
          port = 6379;
          appProtocol = "redis";
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.web.setup = "touch /run/features-setup";
          # Reachable from other containers.
          resources.store.nixosConfig.services.redis.servers."" = {
            bind = null;
            settings.protected-mode = "no";
          };
        };

        nixos = {
          enable = true;
          setup = "touch /run/features-setup";
        };
      };
    };

    test.services = {
      packages = [
        pkgs.curl
        pkgs.redis
        pkgs.socat
      ];
      script = ''
        # `get <url>` fetches a page, with a self-signed certificate.
        get() {
          page=$(curl --insecure --silent --fail --retry 10 --retry-max-time 120 --retry-all-errors "$1")
          echo "$page"
        }
        # `has <line>` checks a line of the last fetched page.
        has() { grep --line-regexp --quiet -- "$1" <<< "$page" || { echo "Missing: $1"; exit 1; }; }

        # `web` through the reverse proxy.
        get https://localhost/some/page
        has "path=/some/page"
        has "setup=yes"
        # Default secrets, in environment variable, file and configuration file.
        has "token=default-token"
        has "file-key=default-file-key"
        has "conf-key=default-file-key"
        # Parameter in configuration file.
        has "conf-greeting=hello"
        # Runtime values. Public URL has the forwarded port of the proxy in
        # containers.
        if [ "$FORGE_RUNTIME" = nixos ]; then
          url=https://localhost
        else
          url=https://localhost:${toString reverseProxy.endpoint.forwardedPort}
        fi
        has "env-domain=localhost"
        has "argv-url=$url"
        has "conf-url=$url"

        # `api` with the prefix stripped, started after the health check of
        # `web` passed.
        get https://localhost/api/items
        has "path=/items"
        has "web-ready=yes"

        # Resource endpoint.
        redis-cli -h localhost ping | grep PONG

        # UDP endpoint.
        echo ping | socat -t 2 - UDP4:localhost:5002 | grep ping

        # Forwarded port of reverse proxy, published on the host only by containers.
        if [ "$FORGE_RUNTIME" = container ]; then
          get "$url/some/page"
          has "path=/some/page"
        fi
      '';
    };
  };
}
