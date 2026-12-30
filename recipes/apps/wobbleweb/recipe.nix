{
  config,
  forge-lib,
  pkgs,
  ...
}:

let
  app = config.apps.wobbleweb;
  usageSnippets = forge-lib.snippets.usage app;
in
{
  apps.wobbleweb = {
    displayName = "WobbleWeb";
    description = "Hybrid graphics editor and coding environment for making and sharing small-scale websites.";
    longDescription = ''
      WobbleWeb (wwwobble) is a hybrid graphics editor and coding environment
      for making and sharing small-scale websites. Dragging elements on the page
      updates the code, and editing the code updates the visual canvas, built
      around open-source HTML web components.
    '';
    categories = with forge-lib.categories; [
      Graphics
      WebDevelopment
    ];
    icon = ./icon.svg;
    usage = ''
      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      Then open
      [http://localhost:${toString app.services.components.wobbleweb.endpoints.web.forwardedPort}](http://localhost:${toString app.services.components.wobbleweb.endpoints.web.forwardedPort})
      in your browser to launch the WobbleWeb editor and documentation.

      ${usageSnippets.see-docs}
    '';

    links = {
      docs = "https://wwwobble.org/docs/";
      source = "https://gitlab.com/ojack/wobble-web";
      website = "https://wwwobble.org";
    };

    ngi.grants = {
      Core = [
        "WobbleWeb"
      ];
    };

    parameters = {
      port = {
        value = 8080;
        description = "Port of the WobbleWeb web interface.";
      };
    };

    services = {
      components.wobbleweb = {
        process.environment = {
          WOBBLEWEB_ROOT = "${pkgs.wobbleweb}";
        };
        process.configData."Caddyfile" = {
          source = ./Caddyfile;
          path = "Caddyfile";
          parameters = [ "port" ];
        };
        process.command = pkgs.caddy;
        process.argv = [
          "run"
          "--adapter"
          "caddyfile"
          "--config"
          "$XDG_CONFIG_HOME/Caddyfile"
        ];
        endpoints = {
          web = {
            port = app.parameters.port;
          };
        };
      };

      runtimes.container.enable = true;
      runtimes.nixos.enable = true;
    };

    test.services.script = ''
      curl="curl --retry 10 --retry-max-time 60 --retry-all-errors"
      $curl -fsS localhost:${toString app.parameters.port} -o index.html
      grep -qi "wobble" index.html
      $curl -fsS localhost:${toString app.parameters.port}/docs/ -o docs.html
      grep -qi "wwwobble" docs.html
    '';
  };
}
