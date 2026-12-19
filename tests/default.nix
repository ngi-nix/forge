# Tests of Forge itself, as flake checks `tests.<name>`.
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
        "tests.eval" = import ./eval.nix { inherit lib pkgs testLib; };
        "tests.features" = features.test;
        "tests.deployment" = import ./deployment.nix { inherit pkgs features; };
      };
    };
}
