{
  getTestOptions,
  lib,
  ...
}:

let
  testOptions = (getTestOptions "app").getSubOptions { };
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
      type = with lib.types; either lines (functionTo lines);
      default = "";
      description = ''
        Script to test application services inside a NixOS machine or container.
        Environment variable `FORGE_RUNTIME` is set to runtime of services,
        `nixos` or `container`.

        A string is a shell script, which runs inside the machine.

        A function is a Python script with access to the test driver, for instance:

        ```nix
        script =
          { nodes, ... }:
          '''
            journal = machine.succeed("journalctl --unit my-service.service")
            assert "Started" in journal
          ''';
        ```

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
  };
}
