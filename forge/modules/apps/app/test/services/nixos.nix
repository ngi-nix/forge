# NixOS test which runs the app services as NixOS services
# (`test-services-nixos` output).
#
# `config` is the test configuration (`apps.<name>.test.services`).
# `nixos` is what the NixOS runtime built
# (`../../services/runtimes/nixos/results.nix`).
{
  lib,

  app,
  config,
  forgeConfig,
  nixos,
  pkgs,
  ...
}:
(pkgs.testers.runNixOSTest {
  name = "${app.name}-test";
  nodes.machine = {
    imports = [
      nixos.nixosModule
      nixos.modules.trial
      config.nixosConfig
    ];
    # Pass entropy from host to VM to prevent slow service startup due to entropy starvation.
    virtualisation.qemu.options = [ "-device virtio-rng-pci" ];
    system.stateVersion = forgeConfig.forge.nixosStateVersion;
    environment.systemPackages = app.programs.packages ++ config.packages;
  };
  inherit (config) testScript;
}).overrideTestDerivation
  (_: lib.optionalAttrs (!config.sandbox) { __noChroot = true; })
