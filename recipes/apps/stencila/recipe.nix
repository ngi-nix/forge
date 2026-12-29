{
  forge-lib,
  config,
  pkgs,
  ...
}:

let
  app = config.apps.stencila;
  usageSnippets = forge-lib.snippets.usage app;
in

{
  pkgs.stencila = {
    build.builders.identity = {
      enable = true;
      # TODO: remove after https://github.com/NixOS/nixpkgs/pull/605578
      derivation = pkgs.callPackage ../../_nixpkgs/stencila/package.nix { };
    };
  };

  apps.stencila = {
    displayName = "Stencila";
    description = "Platform for creating, executing, and publishing data-driven documents.";
    longDescription = ''
      Stencila combines prose, code, and computed output in a single document.
      The CLI works with Stencila Markdown (`.smd`) and other document formats,
      executes code blocks and inline expressions, and renders the result to
      formats such as HTML and plain text.
    '';

    categories = with forge-lib.categories; [
      Documentation
      Publishing
      Science
    ];

    data = {
      example = ./example.smd;
    };

    usage = ''
      This walkthrough assumes you are comfortable in a shell and with basic JavaScript.
      This said, Stencila supports kernels for other languages, such as Python and R.
      To use them, see the note at the end.

      First, ${usageSnippets.run-shell}.

      ##### Get example file

      In a Stencila Markdown (`.smd`) document, a code block tagged `exec` runs code, and inline expressions in backticks reuse the variables defined in that block.
      A kernel is the runtime that evaluates a language and Stencila includes a built-in JavaScript kernel.

      To start, download the example report using the file panel below and save it as `${app.data.example.name}` in the working directory.
      The report counts how many test scores are above a cutoff and calculates their average.

      ````markdown file ${app.data.example.name}
      ${app.data.example}
      ````

      ##### Render the report

      Render the document to HTML and plain text:

      ```bash
      stencila render ${app.data.example.name} report.html report.txt
      ```

      Stencila runs the JavaScript code and writes the results into both outputs.
      Show the computed sentence from the plain-text export:

      ```bash
      tail -n 1 report.txt
      ```

      ```
      4 of 6 scores are above 60, averaging 79.5.
      ```

      Open `report.html` in a browser to see the same sentence in the formatted report.

      ##### Re-render with a different cutoff

      The report reads the optional document argument `limit` and uses 60 when it is omitted:

      ```js
      const cutoff = globalThis.limit ?? 60;
      ```

      Stencila passes everything after `--` to the document as an argument, so we can change the cutoff directly from the command line:

      ```bash
      stencila render ${app.data.example.name} report-80.html report-80.txt -- --limit=80
      tail -n 1 report-80.txt
      ```

      ```
      2 of 6 scores are above 80, averaging 89.5.
      ```

      > [!NOTE]
      > Stencila also supports kernels for other languages, such as Python and R.
      > These kernels require the corresponding language runtimes, which can be listed with `stencila kernels`.
      > Once those tools are available, just replace the `js` language tag with the language name (e.g. `python exec`).
      > Also see the [kernels documentation](https://stencila.io/docs/cli/kernels/).

      ${usageSnippets.see-docs}
    '';

    links = {
      website = "https://stencila.io";
      source = "https://github.com/stencila/stencila";
      docs = "https://stencila.io/docs/";
    };

    icon = ./icon.svg;

    ngi.grants = {
      Core = [
        "Stencila"
      ];
    };

    programs = {
      mainPackage = pkgs.stencila;
      packages = [ pkgs.stencila ];

      runtimes.shell.enable = true;
    };

    test.programs.script = ''
      cp ${app.data.example.path} ${app.data.example.name}

      stencila render ${app.data.example.name} report.html report.txt
      grep -q 'stencila-integer>4</stencila-integer>' report.html
      grep -q 'stencila-number>79.5</stencila-number>' report.html
      grep -q '4 of 6 scores are above 60, averaging 79.5.' report.txt

      stencila render ${app.data.example.name} report-80.html report-80.txt -- --limit=80
      grep -q 'stencila-integer>2</stencila-integer>' report-80.html
      grep -q 'stencila-number>89.5</stencila-number>' report-80.html
      grep -q '2 of 6 scores are above 80, averaging 89.5.' report-80.txt
    '';
  };
}
