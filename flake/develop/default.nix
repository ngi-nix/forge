{ forge-inputs, ... }:
{
  perSystem =
    {
      config,
      pkgs,
      lib,
      ...
    }:

    let
      formatter = pkgs.callPackage ./formatter.nix { inputs = forge-inputs; };

      sphinxDevEnv = config.packages._forge.docs.passthru.mkSphinxEnv (ps: [ ps.sphinx-autobuild ]);

      devShell = pkgs.callPackage ./devshell.nix {
        inputs = forge-inputs;
        inherit formatter;
        extraScope = {
          inherit sphinxDevEnv;
        };
      };

      devPkgs = {
        tools = [
          pkgs.json-diff
          pkgs.nixfmt
        ];

        ui = [
          pkgs.elmPackages.elm
          pkgs.elmPackages.elm-language-server
          pkgs.elmPackages.elm-review
          pkgs.elmPackages.elm-test
          pkgs.elmPackages.elm-test-rs
          pkgs.elmPackages.elm-watch
          pkgs.esbuild
          pkgs.nodejs
          pkgs.watchman
        ];

        ui-test = [
          pkgs.playwright-test
        ];

        dev = [
          pkgs.dive
          pkgs.git-cliff
          pkgs.podman-compose
          pkgs.systemd-manager-tui
          (pkgs.callPackage ../../forge/packages/elm2nix.nix { inherit forge-inputs; })
        ];

        docs = [
          sphinxDevEnv
          pkgs.gnumake
        ];
      };

      allDevPkgs = lib.pipe devPkgs [
        (lib.mapAttrsToList (_: v: v))
        (lib.flatten)
      ];

      filterCommands =
        excludeNames: lib.filter (cmd: !(lib.elem (cmd.package.name or cmd.name) excludeNames));

      mkDevShell =
        {
          fromShell ? devShell,
          packages,
          excludeCommands ? [ ],
        }:

        fromShell.extend (
          final: prev: {
            packages = filterCommands excludeCommands (prev.packages ++ packages);
            defaultCmds = filterCommands excludeCommands prev.defaultCmds;
            formatters = filterCommands excludeCommands prev.formatters;
          }
        );

      devShells = {
        default = mkDevShell {
          packages = allDevPkgs;
        };

        minimal = mkDevShell {
          packages = devPkgs.tools;
          excludeCommands = [
            "dev-docs"
            "forge-update"
            "test-ui"
            "treefmt"
          ];
        };

        ui = mkDevShell {
          fromShell = devShells.minimal;
          packages = devPkgs.ui;
        };

        ci = mkDevShell {
          fromShell = devShells.minimal;
          packages = with devPkgs; ui ++ ui-test;
        };
      };
    in

    {
      formatter = formatter.package;
      devShells = lib.mapAttrs (_: shell: shell.finalPackage) devShells;
    };
}
