{
  forge-lib,
  lib,
  config,
  pkgs,
  ...
}:
let
  app = config.apps.goupile;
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

      It runs as a web service. It has been configured to run on [http://localhost:${toString app.services.components.goupile.endpoints.web.forwardedPort}](http://localhost:${toString app.services.components.goupile.endpoints.web.forwardedPort}).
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
        description = "Port of the Goupile web interface.";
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
        curl="curl --retry 5 --retry-max-time 120 --retry-all-errors"

        $curl --location localhost:${toString app.parameters.port} | grep "Goupile" >/dev/null
      '';
    };
  };
}
