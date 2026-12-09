{
  config,
  forge-lib,
  pkgs,
  ...
}:

let
  app = config.apps.libvips;
  usageSnippets = forge-lib.snippets.usage app;
in
{
  pkgs.vips = {
    build.builders.identity = {
      enable = true;
      # TODO remove once https://github.com/NixOS/nixpkgs/pull/595694 is available
      derivation = pkgs.callPackage ../../_nixpkgs/vips/package.nix { };
    };
  };

  pkgs.vipsdisp = {
    build.builders.identity = {
      enable = true;
      # TODO remove once https://github.com/NixOS/nixpkgs/pull/595694 is available
      derivation = pkgs.callPackage ../../_nixpkgs/vipsdisp/package.nix {
        inherit (pkgs) vips;
      };
    };
  };

  pkgs.nip4 = {
    build.builders.identity = {
      enable = true;
      # TODO remove once https://github.com/NixOS/nixpkgs/pull/597477 is available
      derivation = pkgs.callPackage ../../_nixpkgs/nip4/package.nix {
        inherit (pkgs) vips;
      };
    };
  };

  apps.libvips = {
    displayName = "libvips";
    description = "Fast, low-memory image processing library with CLI and GUI tools.";
    longDescription = ''
      libvips is a fast, low-memory image processing library built for large
      images. It processes images in small tiles across multiple CPU cores
      instead of loading the entire image into memory.

      This environment provides the `vips` command-line tool, the `vipsdisp`
      image viewer, and the `nip4` image processing spreadsheet GUI.
    '';
    categories = with forge-lib.categories; [
      Graphics
      ImageProcessing
      Viewer
    ];

    usage = ''
      First, ${usageSnippets.run-shell}.

      ##### Command-line (`vips`)

      Create a sample image, resize it, and inspect its dimensions:

      ```bash
      ${app.data.cli-example}
      ```

      ##### Image viewer (`vipsdisp`)

      View large or scientific images without loading them completely into RAM:

      ```bash
      vipsdisp sample.png
      ```

      ##### Spreadsheet GUI (`nip4`)

      Build interactive image processing workflows visually:

      ```bash
      nip4
      ```

      ${usageSnippets.see-docs}
    '';

    links = {
      website = "https://www.libvips.org";
      docs = "https://www.libvips.org/API/current/";
      source = "https://github.com/libvips/libvips";
    };

    icon = ./icon.svg;

    ngi.grants = {
      Core = [ "libvips" ];
    };

    data = {
      cli-example = ''
        # Create an 800x600 test image
        vips black sample.png 800 600

        # Create a 200px wide thumbnail
        vips thumbnail sample.png thumb.jpg 200

        # Print image width and height
        vipsheader -f width -f height thumb.jpg
      '';
    };

    programs = {
      packages = with pkgs; [
        vips
        vipsdisp
        nip4
      ];
      runtimes.shell.enable = true;
    };

    test.programs.script = ''
      vips --version | grep -q "${config.pkgs.vips.version}"
      vipsdisp --help | grep -q "vipsdisp"
      nip4 --version | grep -q "${config.pkgs.nip4.version}"

      output=$(sh ${app.data.cli-example.path})
      test -f thumb.jpg
      test "$output" = $'200\n150'
    '';
  };
}
