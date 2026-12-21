{
  forge-lib,
  lib,
  config,
  pkgs,
  ...
}:
let
  app = config.apps.alps;
  usageSnippets = forge-lib.snippets.usage app;

  # Alps is served by the reverse proxy.
  alpsUrl = app.services.reverseProxy.localUrl;

  configFile = app.services.components.alps.process.configData."config.toml".source;
in
{
  pkgs.alps = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.alps;
    };
  };
  apps.alps = {
    displayName = "Alps";
    description = "Simple, extensible webmail client.";
    categories = with forge-lib.categories; [ Email ];
    usage = ''
      Alps is a simple and extensible webmail client. It connects to an existing
      IMAP server for reading mail and an SMTP server for sending mail.

      Update `provider.imap.server` and `smtp.server` in the recipe to point to
      a real IMAP/SMTP server before using it.

      Webmail interface: [${alpsUrl}](${alpsUrl})

      ${usageSnippets.self-signed-certificate}
    '';

    ngi.grants = {
      Commons = [ "Alps" ];
    };

    links = {
      website = "https://git.sr.ht/~migadu/alps";
      source = "https://git.sr.ht/~migadu/alps";
      docs = "https://git.sr.ht/~migadu/alps/tree/main/item/docs/CONFIGURATION.md";
    };

    parameters = {
      port = {
        value = 1323;
        description = "Internal port of the Alps webmail interface, served by the reverse proxy.";
      };
    };

    services = {
      components.alps = {
        process = {
          configModule = {
            inputs = import ./_upstream/config-files.nix;
            modules = [
              {
                settings = {
                  server = {
                    addr = ":${toString app.parameters.port}";
                    # Trust `X-Forwarded-For` and `X-Forwarded-Proto` of the reverse proxy
                    # (rate limiting by client address, HTTPS origin and secure cookies)
                    trusted_proxies = [
                      "127.0.0.0/8"
                      "10.0.0.0/8"
                      "172.16.0.0/12"
                      "192.168.0.0/16"
                      "::1/128"
                      "fc00::/7"
                    ];
                  };
                  provider.imap.server = "imaps://mail.example.com:993";
                  smtp.server = "smtps://mail.example.com:465";
                };
              }
            ];
            settings."config.toml" = [ "settings" ];
            schemas."config.toml" = lib.importJSON ./config.toml.schema.json;
          };
          references.configFile = "https://git.sr.ht/~migadu/alps/tree/main/item/docs/CONFIGURATION.md";
          command = pkgs.alps;
          usageSpec = lib.importJSON ./alps.usage.json;
          argv = [
            "--config"
            "$XDG_CONFIG_HOME/config.toml"
          ];
        };
        endpoints = {
          web = {
            port = app.parameters.port;
            proxy.path = "/";
          };
        };
      };

      runtimes.container.enable = true;
      runtimes.nixos.enable = true;
    };

    test.services.script = ''
      # Through the reverse proxy, with a self-signed certificate
      curl="curl --insecure --retry 10 --retry-max-time 120 --retry-all-errors"
      $curl -fs https://localhost/ | grep -i "alps"

      # A login from the browser passes the origin check (403 if not), and fails on
      # the IMAP server. A login from another origin doesn't pass.
      login() {
        $curl --max-time 60 -s -o /dev/null -w "%{http_code}" --header "Origin: $1" \
          --data "username=user&password=wrong" https://localhost/session
      }
      [ "$(login https://localhost)" != 403 ]
      [ "$(login https://example.org)" = 403 ]
    '';

    test.services.containerScript = ''
      # A file at `/config/config.toml` replaces the file of the image. The
      # default arguments expand `$XDG_CONFIG_HOME`.
      config=$(mktemp --directory)
      sed 's/":${toString app.parameters.port}"/":1324"/' ${configFile} > "$config/config.toml"
      chmod a+r "$config/config.toml"
      podman run --detach --name configured --publish 1324:1324 \
        --volume "$config/config.toml:/config/config.toml:ro" localhost/alps:latest
      curl --retry 10 --retry-max-time 120 --retry-all-errors -fs localhost:1324/ | grep -i "alps"
      podman logs configured 2>&1 | grep --fixed-strings "Config: config.toml -> /config/config.toml"
      podman rm --force configured
    '';
  };
}
