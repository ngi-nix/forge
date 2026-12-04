{
  description = "NGI Forge";

  nixConfig = {
    extra-substituters = [ "https://ngi-forge.cachix.org" ];
    extra-trusted-public-keys = [
      "ngi-forge.cachix.org-1:PK0qK+LhWt4GQVpUtPapyXWxJSM1GhtmPW6CRCoygz0="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    flake-parts.url = "github:hercules-ci/flake-parts";

    module-schema = {
      url = "git+https://git.fediversity.eu/kiara/module-schema?ref=attrname-pattern-unicode";
      flake = false;
    };
    nix-module-form = {
      url = "git+https://git.fediversity.eu/kiara/nix-module-form?ref=attrname-single-field";
      flake = false;
    };
    import-tree.url = "github:vic/import-tree";

    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    elm2nix = {
      url = "github:dwayne/elm2nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-utils = {
      url = "github:imincik/nix-utils";
      flake = false;
    };

    devshell = {
      url = "github:numtide/devshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ self, flake-parts, ... }:

    let
      flake =
        flake-parts.lib.mkFlake
          {
            inherit inputs;
          }
          (flakeArgs: {
            # Uncomment this to enable debug attributes of this flake.
            # https://flake.parts/options/flake-parts.html?highlight=debug#opt-debug
            # debug = true;

            systems = [
              "x86_64-linux"
              # "aarch64-linux"
              # "aarch64-darwin"
              # "x86_64-darwin"
            ];

            imports = [
              ./forge/modules.nix
              ./flake/develop
              ./flake/packages.nix
              ./flake/checks.nix
              ./flake/templates.nix
            ];

            # Export the flake configuration to ease exploration in `nix repl .`.
            #
            # Remark(clarity): like all `unknown` flake outputs,
            # this currently raise a warning in `nix flake check`:
            # > warning: unknown flake output 'flakeConfig'
            # Issue: https://github.com/NixOS/nix/issues/6381
            flake.flakeConfig = flakeArgs.config;
            flake.flakeOptions = flakeArgs.options;
            flake.maintainers = ./maintainers/maintainers-list.nix;

            perSystem =
              { system, ... }:
              {
                forge = {
                  # Expose all `apps` and `pkgs` entries in `packages`,
                  # it's not done by `flakeModules.default`
                  # to not overload `nix flake {show,check}`
                  # when consuming the flake, eg. when deploying an app.
                  enable = true;

                  repositoryUrl = self.sourceInfo.url or "github:ngi-nix/forge";
                };
              };
          });

      # The `apps` output is disallowed because we are exposing `apps` through `packages.${system}`.
      # `flake-parts` creates empty `apps.${system}` by default, so we filter out empty sets.
      apps = inputs.nixpkgs.lib.filterAttrs (_: v: v != { }) (flake.apps or { });
    in
    if apps != { } then
      throw ''
        The top-level `apps` flake output is disallowed in this project.
        We instead treat `apps` as packages and expose them via `packages.''${system}`
        Please remove any direct `apps` definitions which were mistakenly added.
      ''
    else
      builtins.removeAttrs flake [ "apps" ];
}
