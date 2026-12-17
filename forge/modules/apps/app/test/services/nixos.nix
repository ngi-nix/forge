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
  testScript =
    { nodes, ... }:
    ''
      machine.start()
      machine.wait_for_unit("multi-user.target")
      ${lib.concatMapAttrsStringSep "\n" (
        name: _: "machine.wait_for_unit(\"${name}.service\")"
      ) app.services.components}
    ''
    # A string is a shell script, which the machine runs,
    # whereas a function is a Python script for the test driver.
    + lib.optionalString (builtins.isString test.script) ''
      machine.succeed("${pkgs.writeShellScript "${app.name}-test-script" ''
        set -euo pipefail
        export FORGE_RUNTIME=nixos
        ${test.script}
      ''}")
    ''
    + lib.optionalString (lib.isFunction test.script) (
      test.script (lib.intersectAttrs (lib.functionArgs test.script) { inherit nodes; })
    );
}).overrideTestDerivation
  (_: lib.optionalAttrs (!test.sandbox) { __noChroot = true; })
