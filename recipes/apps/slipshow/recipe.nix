{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.slipshow;
  usageSnippets = forge-lib.snippets.usage app;
in
{
  pkgs.slipshow = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.slipshow;
    };
  };
  apps.slipshow = {
    displayName = "Slipshow";
    description = "Innovative presentation tool that moves away from the traditional slide-based approach.";
    categories = with forge-lib.categories; [
      Development
      Publishing
    ];
    usage = ''
      Slipshow is a presentation engine that uses a continuous scrolling canvas
      instead of discrete slides, allowing for more flexible and dynamic presentations.

      First, ${usageSnippets.run-shell}.

      Here is a sample presentation for testing slipshow:

      ```markdown file ${app.data.presentation.name}
      ${app.data.presentation}
      ```

      Compile a Slipshow presentation to HTML:

      ```bash
      slipshow compile ${app.data.presentation.name}
      ```

      Start a live preview server (with auto-reload on file changes):

      ```bash
      slipshow serve ${app.data.presentation.name}
      ```
    '';

    icon = ./icon.svg;

    data = {
      presentation = ./presentation.md;
    };

    links = {
      docs = "https://docs.slipshow.org/en/stable/";
      source = "https://github.com/panglesd/slipshow";
      website = "https://slipshow.org/";
    };

    ngi.grants = {
      Commons = [
        "Slipshow"
      ];
    };

    programs = {
      packages = [
        pkgs.slipshow
      ];

      runtimes.shell.enable = true;
      runtimes.browser.enable = true;
    };

    test.programs.script = ''
      slipshow compile ${app.data.presentation.path} -o presentation.html
      test -s presentation.html
      ${lib.concatMapStringsSep "\n" (t: "test -e ${t}") (lib.attrValues pkgs.slipshow.tests)}
    '';
  };
}
