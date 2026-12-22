{
  forge-lib,
  config,
  pkgs,
  lib,
  ...
}:

let
  app = config.apps.cartes;
  usageSnippets = forge-lib.snippets.usage app;

  port = toString app.parameters.port;

  # Cartes is served directly over HTTP because the package is built with
  # upstream's default .env, which expects the app at http://localhost:8080.
  webUrl = "http://localhost:${toString app.services.components.cartes.endpoints.web.forwardedPort}";
in
{
  pkgs.cartes = {
    build.builders.identity = {
      enable = true;
      # TODO: remove after: https://github.com/NixOS/nixpkgs/pull/602816
      derivation = pkgs.callPackage ../../_nixpkgs/cartes/package.nix { };
    };
  };

  apps.cartes = {
    displayName = "Cartes";
    description = "General-purpose web mapping application built on OpenStreetMap.";
    categories = with forge-lib.categories; [
      Geography
      Maps
    ];
    longDescription = ''
      Cartes is a general-purpose web mapping application built on OpenStreetMap and other open-source tools.
      It's a free web alternative to Google Maps and Apple Maps that lets you search for places and addresses, explore points of interest, and plan routes in an eco-friendly way.
    '';
    usage = ''
      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      When the service is ready, open the [Cartes web interface](${webUrl}) in your browser.

      Once you see the map, pan and zoom until you find a place of interest (or use the search), then click it on the map.
      A side view that contains that place's details will show up on the left.

      Next, to route to that place, can click the "Go there" button and an itinerary will show up where you can pick the starting point.
      Alternatively, click the "Calculate a route" icon on the left panel and the itinerary will show up at the bottom of the side view.

      Optionally, if you want to contribute and edit the map details, click the question mark icon on the left panel (or click on [this page](${webUrl}/?intro=true)) and you can log in to OpenStreetMap, if you have an account.

      ${usageSnippets.see-docs}

      > [!NOTE]
      > This application talks to Cartes' hosted backend services (tiles,
      > geocoding, transit, and routing) for data.
      > If you're interested in a fully self-hosted backend, please let us know
      > in [this issue](https://github.com/ngi-nix/projects/issues/1368).
    '';

    links = {
      website = "https://cartes.app";
      docs = "https://cartes.app/documentation";
      source = "https://codeberg.org/cartes/web";
    };

    ngi.grants = {
      Core = [ "Cartes" ];
    };

    icon = ./icon.svg;

    parameters = {
      port = {
        value = 8080;
        description = "Port of the Cartes web interface.";
      };
    };

    services = {
      components.cartes = {
        process = {
          command = pkgs.cartes;
          argv = [
            "-H"
            "0.0.0.0"
            "-p"
            port
          ];
          packages = with pkgs; [
            cacert
            cartes
            coreutils
          ];
          environment = {
            HOME = "/var/lib/cartes";
            XDG_CACHE_HOME = "/var/lib/cartes/cache";
            NEXT_TELEMETRY_DISABLED = "1";
            SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
          };
        };

        healthcheck = {
          enable = true;
          test = [
            "curl"
            "-fs"
            "http://localhost:${port}/manifest.webmanifest"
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
          };
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.cartes = {
            packages = with pkgs; [
              bash
              cacert
              cartes
              coreutils
            ];
          };
        };

        nixos = {
          enable = true;
          packages = with pkgs; [
            cartes
          ];
        };
      };
    };

    test.services = {
      packages = with pkgs; [ curl ];
      script = ''
        curl="curl --fail --silent --retry 10 --retry-max-time 120 --retry-all-errors"

        $curl "http://localhost:${port}/manifest.webmanifest" | grep "Cartes"
        $curl "http://localhost:${port}/" | grep "<title>Cartes</title>"
        $curl "http://localhost:${port}/?allez=->" | grep "<title>Cartes</title>"
      '';
    };
  };
}
