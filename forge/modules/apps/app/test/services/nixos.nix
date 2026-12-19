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
      nixos.nixosModule
      nixos.modules.trial
      test.nixosConfig
    ];
    # Pass entropy from host to VM to prevent slow service startup due to entropy starvation.
    virtualisation.qemu.options = [ "-device virtio-rng-pci" ];
    system.stateVersion = forgeConfig.forge.nixosStateVersion;
    environment.systemPackages = app.programs.packages ++ test.packages;
  };
  testScript = ''
    machine.start()
    machine.wait_for_unit("multi-user.target")
    ${lib.concatMapAttrsStringSep "\n" (
      name: _: "machine.wait_for_unit(\"${name}.service\")"
    ) app.services.components}
    machine.succeed("${pkgs.writeShellScript "${app.name}-test-script" ''
      set -euo pipefail
      export FORGE_RUNTIME=nixos
      ${test.script}
    ''}")
  '';
}).overrideTestDerivation
  (_: lib.optionalAttrs (!test.sandbox) { __noChroot = true; })
