{
  lib,

  app,
  config,
  forgeConfig,
  pkgs,
  ...
}:
{
  options = {
    testScript = lib.mkOption {
      internal = true;
      type = lib.types.str;
      default = ''
        machine.start()
        machine.wait_for_unit("multi-user.target")
        ${lib.concatMapAttrsStringSep "\n" (
          name: _: "machine.wait_for_unit(\"${name}.service\")"
        ) app.services.components}
        machine.succeed("${pkgs.writeShellScript "${app.name}-test-script" ''
          set -euo pipefail
          ${config.script}
        ''}")
      '';
      description = "Python test script passed to the NixOS test driver.";
    };

    result.nixos = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.package;
      description = "NixOS test derivation.";
    };
  };

  config = {
    result.nixos =
      (pkgs.testers.runNixOSTest {
        name = "${app.name}-test";
        nodes.machine = {
          imports = [
            app.services.runtimes.nixos.result.nixosModule
            config.nixosConfig
          ];
          # Pass entropy from host to VM to prevent slow service startup due to entropy starvation.
          virtualisation.qemu.options = [ "-device virtio-rng-pci" ];
          system.stateVersion = forgeConfig.forge.nixosStateVersion;
          environment.systemPackages = app.programs.packages ++ config.packages;
          forge.apps.${app.name} = {
            useDefaultSecrets = true;
          }
          // lib.optionalAttrs app.services.reverseProxy.enable {
            # Use a self-signed certificate.
            reverseProxy.orderCertificate = false;
          };
        };
        inherit (config) testScript;
      }).overrideTestDerivation
        (_: lib.optionalAttrs (!config.sandbox) { __noChroot = true; });
  };
}
