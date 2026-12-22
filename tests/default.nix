# Tests of Forge itself, as flake checks `tests-apps-<name>` and
# `tests-pkgs-<name>`.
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
      appFixtures = testLib.evalForge { imports = [ ./apps/fixtures/features/recipe.nix ]; };
      features = appFixtures.packages."apps.features";
    in
    {
      checks = {
        tests-apps-eval = import ./apps/eval.nix { inherit lib pkgs testLib; };
        tests-pkgs-eval = import ./pkgs/eval.nix { inherit lib pkgs testLib; };
        tests-apps-features = features.test;
        # Without nested derivations, as other checks (see `flake/checks.nix`).
        tests-apps-deployment = lib.removeAttrs (import ./apps/deployment.nix { inherit pkgs features; }) [
          "driver"
          "driverInteractive"
          "test"
        ];
      };
    };
}
