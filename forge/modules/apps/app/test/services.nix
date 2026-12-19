{
  app,
  getTestOptions,
  config,
  lib,
  pkgs,
  ...
}:

let
  testOptions = (getTestOptions config "app").getSubOptions { };
in

{
  options = {
    inherit (testOptions)
      nixosConfig
      packages
      sandbox
      broken
      ;

    script = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = ''
        Script to test application services inside a NixOS machine or container.

        Launch tests with:

        ```
        nix build .#apps.<app-name>.test-services-container
        nix build .#apps.<app-name>.test-services-nixos
        ```
      '';
      example = ''
        curl --fail http://localhost:5000 | grep "Hello"
      '';
    };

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
  };
}
