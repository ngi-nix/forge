{
  config,
  lib,
  pkgs,
  self-inputs,
  forge-inputs,
  system,
  ...
}:
let
  forge-lib = (import ../lib.nix { inherit lib; }).flake.lib;

  # Outside of `getTestOptions`, which takes another `config`.
  forgeConfig = config;
in
{
  options.forge = lib.mkOption {
    description = "Module-system framework for building packages and apps (eg. NixOS VMs, or Podman containers) using those packages.";
    default = { };
    type = lib.types.submoduleWith {
      # This `specialArgs` is going to be inherited down by all the submodules.
      # In particular it will provide a `pkgs` augmented with the packages from the forge.
      specialArgs = {
        inherit system forgeConfig;
        inputs = self-inputs;
        inherit forge-inputs;
        # Evaluate the image variants one time for all the apps.
        # A NixOS evaluation for each app uses too much memory.
        forgeImageVariants =
          lib.attrNames
            (forge-inputs.nixpkgs.lib.nixosSystem {
              inherit system;
              modules = [ ];
            }).config.image.modules;
        # Avoid an infinite recursion when generating `options`
        # (eg. with `forge-lib.mkAliasOptionModule`)
        # from a `forge-lib` that would otherwise be taken from `config._module.args.forge-lib`.
        inherit forge-lib;
        pkgs =
          # This is the `_module.args.pkgs` in `perSystem`.
          # it not necessarily the builder's native `pkgs`
          # (eg. it can be `pkgsCross.riscv64`).
          pkgs
          # Merge (`//`) the forge packages instead of using an overlay (`pkgs.extend`),
          # because an overlay must compute its values only from the `prev` in `(_final: prev: …)`,
          # never from a fixed package set like the one in
          # `config.forge.pkgs.${pkg}.result.derivation`.
          #
          # Indeed, an overlay is applied to every splice
          # (eg. `buildPackages` and target `pkgs`),
          # so using a fixed package set would cause
          # the same `config.forge.pkgs.${pkg}.result.derivation`
          # to be injected in all splices, which would mix packages
          # from different splices, which can't possibly work well.
          #
          # Here `config.forge.pkgs.${pkg}.result.derivation` is the same splice as `pkgs`
          # so the merge is correct.
          #
          # Note also that no check for `unfree` is done at this level.
          // lib.mapAttrs (pkgName: pkg: pkg.result.derivation) config.forge.pkgs
          // {
            # `pkgs.pkgsOriginal` provides packages from the original `pkgs` (usually from Nixpkgs)
            # Eg. `pkgs.pkgsOriginal.offen` (Nixpkgs) and `pkgs.offen` (ngi-forge).
            # Note that as a consequence, all dependencies of those packages
            # remain those coming from the original `pkgs`,
            # even when they happen to also be packaged in the forge.
            pkgsOriginal = pkgs;
          };
        lib = lib // {
          maintainers =
            (import "${forge-inputs.nixpkgs}/maintainers/maintainer-list.nix")
            // lib.foldl' (acc: path: acc // import path) { } config.forge.maintainers;
        };
        getTestOptions =
          config: type:
          lib.types.submodule (
            lib.modules.importApply ./common/test-options.nix {
              inherit config type;
              inherit (forgeConfig.forge) nixosStateVersion;
            }
          );
      };
      modules = [
        ./cross-system.nix
        {
          options = {
            enable = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = ''
                Whether to expose applications and packages by default in flake's `packages`.
                If set it also expose internal packages within `_forge` in `packages`.
              '';
            };
            maintainers = lib.mkOption {
              type = lib.types.listOf lib.types.path;
              default = [ forge-inputs.self.maintainers ];
              defaultText = lib.literalExpression "[ inputs.ngi-forge.maintainers ]";
              description = ''
                Paths to files containing a list of Forge maintainers.
                Each file must follow the format of the
                [Nixpkgs maintainer-list.nix file](https://github.com/NixOS/nixpkgs/blob/master/maintainers/maintainer-list.nix).'';
              example = lib.literalExpression ''
                [ inputs.ngi-forge.maintainers
                ./maintainers/maintainers-list.nix ]
              '';
            };

            repositoryUrl = lib.mkOption {
              type = lib.types.str;
              default = "github:ngi-nix/forge";
              example = "github:ngi-nix/forge";
              description = "URL of the Forge repository.";
            };

            categories = lib.mkOption {
              type = lib.types.attrsOf (lib.types.submodule ./apps/app/categories.nix);
              default = forge-lib.categories;
              description = "Application categories, by name.";
              internal = true;
            };

            allowUnfree = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Whether to allow building unfree packages and apps.";
            };

            nixosStateVersion = lib.mkOption {
              type = lib.types.str;
              internal = true;
              readOnly = true;
              default = "26.11";
              description = ''
                NixOS `system.stateVersion` of the NixOS VM, container resources and
                tests, and the initial value in the deployment flake generated by the UI.
              '';
            };
          };
        }
      ];
    };
  };
}
