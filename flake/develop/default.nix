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

      devShell = pkgs.callPackage ./devshell.nix {
        inputs = forge-inputs;
        inherit formatter;
      };

      # Attribute set containing packages from ./commands
      devCommands = lib.pipe devShell.commands [
        (lib.map (x: {
          name = x.package.pname or x.package.name or x.name;
          value = x.package or x.command;
        }))
        (lib.listToAttrs)
      ];

      devPkgs = {
        tools = [
          # mocha's yargs fails under Node 26 ESM checks during npmBuildScript = "test".
          # TODO remove once https://github.com/NixOS/nixpkgs/pull/608554 is available
          (pkgs.json-diff.overrideAttrs { dontNpmBuild = true; })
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

        docs = config.packages._forge.docs.nativeBuildInputs ++ [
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
      # TODO: expose other commands?
      packages.forge-update = devCommands.forge-update;
    };
}
