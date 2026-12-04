{
  lib,
  specialArgs,
  ...
}:
{
  options = {
    programs = lib.mkOption {
      type = lib.types.submoduleWith {
        inherit specialArgs;
        modules = [ ./programs.nix ];
      };
      default = { };
      description = "Program test configuration.";
    };

    services = lib.mkOption {
      type = lib.types.submoduleWith {
        inherit specialArgs;
        modules = [ ./services ];
      };
      default = { };
      description = "Services test configuration.";
    };

    extra = lib.mkOption {
      type = lib.types.attrsOf lib.types.package;
      default = { };
      description = ''
        Extra tests to run alongside the application's program and service tests,
        such as upstream `passthru.tests` from Nixpkgs or custom test derivations.

        Each entry is linked into the application's aggregated test output and
        included in `nix flake check`.

        Launch all tests with:

        ```
        nix build .#apps.<app-name>.test
        ```
      '';
      example = lib.literalExpression "pkgs.slipshow.tests";
    };
  };
}
