{
  lib,

  app,
  config,
  pkgs,
  ...
}:
{
  options = {
    testScript = lib.mkOption {
      internal = true;
      # A function of the nodes, which the driver calls with them: the Python of the test is
      # applied to the same nodes, so it can read the configuration of the machine that the
      # test evaluates, and one that ignores them is called with the arguments it takes.
      type = lib.types.functionTo lib.types.lines;
      default =
        { nodes, ... }:
        ''
          machine.start()
          machine.wait_for_unit("multi-user.target")
          ${lib.concatMapAttrsStringSep "\n" (
            name: _: "machine.wait_for_unit(\"${name}.service\")"
          ) app.services.components}
        ''
        # A string is a shell script, which the machine runs; a function is Python of the
        # driver, appended at its top level, where an indented line would not be valid code.
        + lib.optionalString (builtins.isString config.script) ''
          machine.succeed("${pkgs.writeShellScript "${app.name}-test-script" ''
            set -euo pipefail
            ${config.script}
          ''}")
        ''
        + lib.optionalString (lib.isFunction config.script) (
          config.script (lib.intersectAttrs (lib.functionArgs config.script) { inherit nodes; })
        );
      description = "Python test script passed to the NixOS test driver.";
    };

    result.build = lib.mkOption {
      internal = true;
      type = lib.types.package;
      description = "NixOS test derivation.";
    };
  };

  config = {
    result.build =
      (pkgs.testers.runNixOSTest {
        name = "${app.name}-test";
        nodes.machine = {
          imports = [
            app.services.runtimes.nixos.result.nixosModule
            app.services.runtimes.nixos.result.modules.trial
            config.nixosConfig
          ];
          # Pass entropy from host to VM to prevent slow service startup due to entropy starvation.
          virtualisation.qemu.options = [ "-device virtio-rng-pci" ];
          system.stateVersion = "25.11";
          environment.systemPackages = app.programs.packages ++ config.packages;
        };
        inherit (config) testScript;
      }).overrideTestDerivation
        (_: lib.optionalAttrs (!config.sandbox) { __noChroot = true; });
  };
}
