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
  alpsUrl = "https://localhost:${toString app.services.reverseProxy.endpoint.forwardedPort}";
in
{
  pkgs.alps = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.alps.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
          # Accept the `https://` origin of requests from the reverse proxy
          ./trust-forwarded-proto.patch
        ];
      });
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

    links = {
      website = "https://git.sr.ht/~migadu/alps";
      source = "https://git.sr.ht/~migadu/alps";
      docs = "https://git.sr.ht/~migadu/alps/tree/main/item/docs/CONFIGURATION.md";
    };

    ngi.grants = {
      Commons = [ "Alps" ];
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
          configData."config.toml" = {
            text = ''
              [server]
              addr = ":${toString app.parameters.port}"
              # Trust `X-Forwarded-For` and `X-Forwarded-Proto` of the reverse proxy
              # (rate limiting by client address, HTTPS origin and secure cookies)
              trusted_proxies = [ "127.0.0.0/8", "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "::1/128", "fc00::/7" ]

              [provider]
              type = "imap"

              [provider.imap]
              server = "imaps://mail.example.com:993"

              [smtp]
              server = "smtps://mail.example.com:465"
            '';
            path = "config.toml";
          };

          command = pkgs.alps;

          argv = [
            "-config"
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

      runtimes = {
        container.enable = true;
        nixos.enable = true;
      };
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
  };
}
