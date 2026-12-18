{
  forge-lib,
  lib,
  config,
  pkgs,
  ...
}:
let
  app = config.apps.repath-studio;
  usageSnippets = forge-lib.snippets.usage app;
in
{
  pkgs.repath-studio = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.repath-studio;
    };
  };

  apps.repath-studio = {
    displayName = "Repath Studio";
    description = "SVG editor written in Clojurescript.";
    categories = with forge-lib.categories; [
      Development
      VectorGraphics
    ];
    longDescription = ''
      Repath Studio is a cross platform vector graphics editor, that combines procedural tooling with traditional design workflows.
      It includes an interactive shell, which allows evaluating code to generate shapes, or even extend the editor on the fly.
    '';
    usage = ''
      First, ${usageSnippets.run-program}.

      The svg editor, aside from visual editing supports manipulating the elements from the repl using one of Python, Clojure or javascript.

      #### Web Application & Schema Explorer

      You can view the official hosted web app [here](https://app.repath.studio/) and the schema explorer [here](https://repath.studio/schema-explorer/). Or you can run them yourself:

      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      The **repath-studio-web** service serves the browser-based web application and schema explorer at
      [http://localhost:${toString app.services.components.repath-studio-web.endpoints.web.forwardedPort}](http://localhost:${toString app.services.components.repath-studio-web.endpoints.web.forwardedPort}) and [http://localhost:${toString app.services.components.repath-studio-web.endpoints.web.forwardedPort}/schema-explorer](http://localhost:${toString app.services.components.repath-studio-web.endpoints.web.forwardedPort}/schema-explorer).
    '';

    icon = ./icon.svg;

    links = {
      website = "https://repath.studio";
      source = "https://github.com/repath-studio/repath-studio";
      docs = "https://repath.studio/get-started/interactive-shell";
    };

    ngi.grants = {
      Commons = [ "RepathStudio" ];
    };

    programs = {
      mainPackage = pkgs.repath-studio;
      runtimes.program.enable = true;
    };

    parameters = {
      port = {
        value = 8080;
        description = "Port of the Repath Studio web interface.";
      };
    };

    services = {
      components.repath-studio-web = {
        process.environment = {
          REPATH_STUDIO_WEB_ROOT = "${pkgs.repath-studio-web}/share/repath-studio-web";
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

    test = {
      services.script = ''
        curl="curl --retry 10 --retry-max-time 60 --retry-all-errors"
        $curl localhost:${toString app.parameters.port} | grep -i "Repath Studio" > /dev/null
        $curl localhost:${toString app.parameters.port}/schema-explorer/ | grep -i "Schema Explorer" > /dev/null
      '';
    };
  };
}
