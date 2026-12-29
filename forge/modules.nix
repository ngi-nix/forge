{
  inputs,
  lib,
  flake-parts-lib,
  ...
}:
let
  # A let-binding must be used to be able to both use and export `flakeModules`.
  flakeModules = {
    base = flakeArgs: {
      imports = [
        ./lib.nix
        {
          # Expose the `inputs` from `ngi-forge`
          # Note that this `inputs` is always `ngi-forge`'s,
          # even when `flakeModules.base` has been imported in another `flake.nix`.
          _module.args.forge-inputs = inputs;
        }
      ];
      options.perSystem = flake-parts-lib.mkPerSystemOption (
        {
          pkgs,
          system,
          config,
          forge-inputs,
          extendModules,
          ...
        }:
        {
          imports = [
            # Definitions of options under `forge`.
            ./modules/apps.nix
            ./modules/pkgs.nix
            ./modules/forge.nix
            # Packages building the forge.
            ./packages.nix
          ];

          _module.args.self-inputs = flakeArgs.inputs;
          _module.args.flake-parts-lib = flake-parts-lib;
          _module.args.forge-inputs = inputs;
          _module.args.forge-lib = forge-inputs.self.lib;
          # Builds CycloneDX SBOMs (eg. `.#pkgs.<name>.sbom`).
          _module.args.bombon = import forge-inputs.bombon { inherit pkgs; };

          # Do not require users to pin their own `inputs.nixpkgs`.
          _module.args.pkgs = lib.mkDefault (
            import forge-inputs.nixpkgs {
              inherit (config.forge) crossSystem;
              config.allowUnfree = config.forge.allowUnfree;
              inherit system;
            }
          );

          # Flake `packages` with unfree packages and apps allowed, to use them
          # without changing `forge.allowUnfree` of the flake, for example
          # `nix run .#unfree.apps.<name>.program`. Evaluated only when used.
          #
          # A flake which sets its own `pkgs` must allow unfree packages in it.
          legacyPackages.unfree =
            if config.forge.allowUnfree then
              config.packages
            else
              (extendModules { modules = [ { forge.allowUnfree = lib.mkForce true; } ]; }).config.packages;

          # See: https://github.com/ngi-nix/forge/issues/1020
          formatter = pkgs.lib.mkDefault pkgs.nixfmt-tree;
        }
      );
    };
    recipes = {
      options.perSystem = flake-parts-lib.mkPerSystemOption {
        forge = inputs.import-tree ../recipes;
      };
    };
    # By default ngi-forge's recipes are included,
    # users not interested in them must only import `flakeModules.base` instead.
    default.imports = [
      flakeModules.base
      flakeModules.recipes
    ];
  };
in
{
  imports = [
    # `flake.flakeModules` :: lazyAttrsOf deferredModule
    # are modules to generate outputs of a flake.nix
    inputs.flake-parts.flakeModules.flakeModules
    flakeModules.default
  ];
  flake = {
    inherit flakeModules;
  };
}
