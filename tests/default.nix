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
      pkgFixtures = testLib.evalForge { imports = [ ./pkgs/fixtures/features/recipe.nix ]; };

      # Without nested derivations of NixOS tests, as other checks (see
      # `flake/checks.nix`).
      withoutNested =
        test:
        lib.removeAttrs test [
          "driver"
          "driverInteractive"
          "test"
        ];
    in
    {
      checks = {
        tests-apps-eval = import ./apps/eval.nix { inherit lib pkgs testLib; };
        tests-apps-sbom = import ./apps/sbom.nix {
          inherit
            lib
            pkgs
            self
            system
            features
            ;
        };
        tests-apps-features = features.test;
        tests-apps-deployment = withoutNested (import ./apps/deployment.nix { inherit pkgs features; });
        tests-pkgs-eval = import ./pkgs/eval.nix { inherit lib pkgs testLib; };
        tests-pkgs-sbom = import ./pkgs/sbom.nix { inherit lib pkgs testLib; };
        tests-pkgs-features = pkgFixtures.packages."pkgs.features".test;
        tests-pkgs-features-nixos = withoutNested pkgFixtures.packages."pkgs.features-nixos".test;
      };
    };
}
