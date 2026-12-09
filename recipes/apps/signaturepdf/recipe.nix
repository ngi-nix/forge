{
  forge-lib,
  lib,
  config,
  pkgs,
  ...
}:
let
  app = config.apps.signaturepdf;
in
{
  pkgs.signaturepdf = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.signaturepdf;
    };
  };

  apps.signaturepdf = {
    displayName = "Signature PDF";
    description = "Self-hosted tool to add signature to PDFs.";
    categories = with forge-lib.categories; [
      Development
      Office
    ];
    usage = ''
      Signature PDF is a web application for signing PDFs, alone or with
      others, as well as organizing pages (merge, sort, rotate, delete,
      extract), editing metadata, and compressing PDF files.

      Web interface: [http://localhost:${toString app.services.components.signaturepdf.endpoints.web.forwardedPort}](http://localhost:${toString app.services.components.signaturepdf.endpoints.web.forwardedPort})
    '';

    icon = ./icon.svg;

    links = {
      website = "https://pdf.24eme.fr";
      docs = "https://github.com/24eme/signaturepdf#readme";
      source = "https://github.com/24eme/signaturepdf";
    };

    ngi.grants = {
      Commons = [
        "SignaturePDF-UX"
      ];
      Review = [
        "SignaturePDF"
      ];
    };

    parameters = {
      port = {
        value = 8080;
        description = "Port of the Signature PDF web interface.";
      };
    };

    services = {
      components.signaturepdf = {
        process = {
          command = pkgs.signaturepdf.overrideAttrs (old: {
            # signaturepdf package binds to localhost only
            # which is not accessible from outside the container
            # We need to change it to bind to 0.0.0.0
            installPhase = builtins.replaceStrings [ "localhost:\$port" ] [ "0.0.0.0:\$port" ] old.installPhase;
          });

          argv = [
            (toString app.parameters.port)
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
      $curl localhost:${toString app.parameters.port} | grep "Signature PDF"
    '';
  };
}
