# NixOS test which runs the app services as NixOS services
# (`test-services-nixos` output).
#
# `test` is the test configuration (`apps.<name>.test.services`).
# `nixos` is what the NixOS runtime built
# (`../../services/runtimes/nixos/results.nix`).
{
  lib,

  app,
  test,
  forgeConfig,
  nixos,
  pkgs,
  ...
}:
(pkgs.testers.runNixOSTest {
  name = "${app.name}-test";
  nodes.machine = {
    imports = [
      nixos.trial.module
      test.nixosConfig
    ];
    # Pass entropy from host to VM to prevent slow service startup due to entropy starvation.
    virtualisation.qemu.options = [ "-device virtio-rng-pci" ];
    system.stateVersion = forgeConfig.forge.nixosStateVersion;
    environment.systemPackages = app.programs.packages ++ test.packages;
  };
  inherit (test) testScript;
}).overrideTestDerivation
  (_: lib.optionalAttrs (!test.sandbox) { __noChroot = true; })
