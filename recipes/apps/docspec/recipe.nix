{
  config,
  pkgs,
  forge-lib,
  lib,
  ...
}:

let
  app = config.apps.docspec;
  usageSnippets = forge-lib.snippets.usage app;
in

{
  apps.docspec = {
    displayName = "DocSpec";
    description = "Document conversion SDK for rich text formats.";
    categories = with forge-lib.categories; [
      Development
      Office
    ];
    usage = ''
      ##### Convert document with CLI

      First, ${usageSnippets.run-shell}.

      Then, clone the project repository:

      ```bash
      git clone ${app.links.source} docspec
      cd docspec
      ```

      Next, convert one of the test documents to a BlockNote JSON, since it's currently the best-supported output format:

      ```bash
      ${app.data.testProgram}
      ```

      For a list of supported formats and their status, run:

      ```bash
      docspec convert --help
      ```

      ##### Convert document with server

      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      Then, send a markdown document to the server:

      ```bash
      ${app.data.testService}
      ```

      For more information regarding the endpoint, header and format reference, see the [`docspec-http`](${app.links.source}/tree/main/crates/docspec-http) page.
    '';

    data = {
      testProgram = "docspec convert tests/fixtures/docx/pandoc/headers.docx --output blocknote.json";
      testService = ''
        curl -X POST http://localhost:${toString app.parameters.port}/conversion \
             -H 'Content-Type: text/markdown' \
             -d '# Hello' '';
    };

    links = {
      website = "https://github.com/docspec/docspec";
      docs = "https://github.com/docspec/docspec#readme";
      source = "https://github.com/docspec/docspec";
    };

    ngi.grants = {
      Commons = [
        "DocSpec-WASM"
      ];
    };

    programs = {
      mainPackage = pkgs.docspec;
      packages = [ pkgs.docspec ];
      runtimes.shell.enable = true;
      runtimes.program.enable = true;
    };

    parameters = {
      port = {
        value = 3030;
        description = "Port of the docspec HTTP API.";
      };
    };

    services = {
      components.docspec = {
        process = {
          command = pkgs.docspec;

          argv = [
            "http"
            "--host"
            "0.0.0.0"
            "--port"
            (toString app.parameters.port)
          ];
        };

        endpoints = {
          api = {
            port = app.parameters.port;
          };
        };

        healthcheck = {
          enable = true;
          test = [
            "${lib.getExe pkgs.curl}"
            "-fs"
            "http://localhost:${toString app.parameters.port}/health"
          ];
          packages = [ pkgs.curl ];
          interval = "3s";
          timeout = "3s";
          startPeriod = "10s";
          retries = 10;
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.docspec = {
            packages = with pkgs; [
              docspec
              coreutils
              bash
            ];
          };
        };

        nixos = {
          enable = true;
          packages = with pkgs; [
            docspec
          ];
        };
      };
    };

    test.programs.script = ''
      cp -r ${pkgs.docspec.src}/. .
      ${app.data.testProgram}
    '';

    test.services.script = ''
      alias curl="curl --retry 10 --retry-max-time 120 --retry-all-errors"
      ${app.data.testService}
    '';
  };
}
