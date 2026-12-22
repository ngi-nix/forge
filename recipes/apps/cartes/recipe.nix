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
  cartesUrl = app.services.reverseProxy.localUrl;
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
      Cartes runs in the browser and requires JavaScript and WebGL.

      > [!NOTE]
      > This application talks to Cartes' hosted backend services for tiles,
      > geocoding, transit, and routing. A local instance serves the frontend
      > only, so if you need a fully self-hosted backend, please see
      > [this issue](https://github.com/ngi-nix/projects/issues/1368).

      ${usageSnippets.self-signed-certificate}

      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      When the service is ready, open [Cartes](${cartesUrl}) in your browser.

      ##### Find a place

      Search for `Louvre Museum, Paris` and choose the museum from the results.
      Its place panel opens on the left with the name, category, address, and other details.

      Zoom in on the map to see the building outline and nearby points of interest.

      ##### Plan a route

      To plan a route to the Louvre, click "Go there" in its place panel.
      This opens the route planner with the Louvre as the destination.
      Enter `Notre-Dame de Paris` as the starting point and choose a transport mode such as "Walk".

      Cartes draws the route and shows its distance, estimated time, and an Options section with choices such as "Less noise".
      Click "Go" next to the mode tabs to open the navigation view, where Cartes uses your location to track your progress.

      ##### Edit OpenStreetMap data

      Once a place is open, click "Edit this place" to change its OpenStreetMap data.
      Choose a field such as "Name" or "Opening hours", make the change, and click "Confirm" to review it.
      When you click "Save and send", Cartes asks you to log in to OpenStreetMap before submitting the change.

      The edit becomes a public OpenStreetMap changeset, so only change information you can verify.

      ${usageSnippets.see-docs}
    '';

    links = {
      website = "https://cartes.app";
      docs = "https://cartes.app/documentation";
      source = "https://codeberg.org/cartes/web";
    };

    ngi.grants = {
      Core = [
        "Cartes"
      ];
    };

    icon = ./icon.svg;

    parameters = {
      port = {
        value = 8080;
        description = "Internal port of the Cartes web interface, served by the reverse proxy.";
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
            CARTES_PUBLIC_URL = app.services.reverseProxy.publicUrl;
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
            proxy.path = "/";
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
      script = ''
        curl="curl --insecure --fail --silent --retry 10 --retry-max-time 120 --retry-all-errors"

        $curl https://localhost/manifest.webmanifest | grep '"start_url":"https://localhost'
        $curl https://localhost/ | grep "<title>Cartes</title>"
        $curl "https://localhost/?allez=->" | grep "<title>Cartes</title>"
      '';

      # The ~2.5 GiB cartes package and its container image need more than the
      # default 4 GiB disk in the container test VM.
      nixosConfig.virtualisation.diskSize = lib.mkForce 16384;
    };
  };
}
