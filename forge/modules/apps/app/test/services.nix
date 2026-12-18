{
  getTestOptions,
  config,
  lib,
  ...
}:

let
  testOptions = (getTestOptions config "app").getSubOptions { };
in

{
  imports = [
    ./services/nixos.nix
    ./services/container.nix
  ];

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

    result = {
      # HACK:
      # Prevent toJSON from attempting to convert the `build` options,
      # which won't work because they are whole NixOS test evaluations.
      __toString = lib.mkOption {
        internal = true;
        readOnly = true;
        type = with lib.types; functionTo str;
        default = self: "nixos-test";
      };
    };
  };
}
