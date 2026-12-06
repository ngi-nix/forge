{
  forge-lib,
  lib,
  config,
  pkgs,
  ...
}:
let
  app = config.apps.goupile;
  usageSnippets = forge-lib.snippets.usage app;

  # Goupile is served by the reverse proxy.
  goupileUrl = app.services.reverseProxy.localUrl;
in
{
  pkgs.goupile = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.goupile;
    };
  };
  apps.goupile = {
    displayName = "Goupile";
    description = "Free design tool for secure forms including Clinical Report Forms (eCRF).";
    categories = with forge-lib.categories; [ Uncategorised ];
    usage = ''
      Goupile is a tool for creating secure forms, especially Clinical Report Forms (eCRF).

      It runs as a web service on [${goupileUrl}](${goupileUrl}).
      ${usageSnippets.self-signed-certificate}
    '';

    icon = ./icon.svg;

    links = {
      website = "https://goupile.org/en";
      source = "https://github.com/Koromix/rygel";
      docs = "https://goupile.org/en/docs";
    };

    ngi.grants = {
      Core = [ "Goupile" ];
    };

    parameters = {
      port = {
        value = 8181;
        description = "Internal port of the Goupile web interface, served by the reverse proxy.";
      };
    };

    services = {
      components = {
        goupile = {
          process.command = pkgs.goupile;
          # Run `usage generate json --file goupile.usage.kdl` after a change
          # of `goupile.usage.kdl`.
          process.usageSpec = lib.importJSON ./goupile.usage.json;
          process.argv = [
            "-C"
            "${pkgs.replaceVars ./goupile.ini { inherit (app.parameters) port; }}"
          ];
          endpoints = {
            web = {
              port = app.parameters.port;
              proxy.path = "/";
            };
          };
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.goupile.packages = [ pkgs.goupile ];
        };

        nixos = {
          enable = true;
        };
      };
    };

    test.services = {
      script = ''
        # Through the reverse proxy, with a self-signed certificate
        curl="curl --insecure --retry 5 --retry-max-time 120 --retry-all-errors"

        $curl --location https://localhost | grep "Goupile" >/dev/null
      '';
    };
  };
}
