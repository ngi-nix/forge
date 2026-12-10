{
  forge-lib,
  lib,
  config,
  pkgs,
  ...
}:
let
  app = config.apps.texlyre;
in
{
  pkgs.texlyre = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.texlyre;
    };
  };

  apps.texlyre = {
    displayName = "Texlyre";
    description = "Local-first real-time LaTeX and Typst collaboration platform with offline editing capabilities.";
    categories = with forge-lib.categories; [
      Office
      P2P
    ];
    usage = ''
      TeXlyre is a local-first, real-time LaTeX and Typst collaboration platform.
      Documents are stored locally in the browser (IndexedDB) and synchronized
      with collaborators peer-to-peer over WebRTC, so editing keeps working
      offline.

      Web interface: [http://localhost:${toString app.services.components.texlyre.endpoints.web.forwardedPort}](http://localhost:${toString app.services.components.texlyre.endpoints.web.forwardedPort})
    '';

    icon = ./icon.svg;

    links = {
      website = "https://texlyre.github.io";
      source = "https://github.com/texlyre/texlyre";
      docs = "https://texlyre.github.io/docs/intro";
    };

    ngi.grants = {
      Commons = [
        "Texlyre"
      ];
    };

    parameters = {
      port = {
        value = 3000;
        description = "Port of the TeXlyre web interface.";
      };
    };

    services = {
      components.texlyre = {
        process = {
          command = pkgs.texlyre;

          argv = [
            "-l"
            "tcp://0.0.0.0:${toString app.parameters.port}"
          ];
        };

        endpoints = {
          web = {
            port = app.parameters.port;
          };
        };
      };

      runtimes = {
        container.enable = true;
        nixos.enable = true;
      };
    };

    test.services.script = ''
      curl="curl --retry 5 --retry-max-time 120 --retry-all-errors"
      $curl localhost:${toString app.parameters.port} | grep "TeXlyre"
    '';
  };
}
