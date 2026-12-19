# Tests of Forge itself, as flake checks `tests-<name>`.
{ self, ... }:
{
  perSystem =
    {
      lib,
      pkgs,
      system,
      ...
    }:
    let
      testLib = import ./lib.nix {
        inherit
          self
          lib
          pkgs
          system
          ;
      };
      fixtures = testLib.evalForge { imports = [ ./fixtures/features/recipe.nix ]; };
      features = fixtures.packages."apps.features";
    in
    {
      checks = {
        tests-eval = import ./eval.nix { inherit lib pkgs testLib; };
        tests-features = features.test;
        # Without nested derivations, as other checks (see `flake/checks.nix`).
        tests-deployment = lib.removeAttrs (import ./deployment.nix { inherit pkgs features; }) [
          "driver"
          "driverInteractive"
          "test"
        ];
      };
    };
}
