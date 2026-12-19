# Helpers of Forge tests.
{
  self,
  lib,
  pkgs,
  system,
}:
{
  # Evaluates a separate Forge instance with `forgeModule` (recipes), like a
  # Forge provider does. Returns its `config` and flake `packages`.
  evalForge =
    forgeModule:
    let
      outputs =
        self.inputs.flake-parts.lib.mkFlake
          {
            inputs = {
              self = outputs;
              ngi-forge = self;
            };
          }
          {
            # Exposes `allSystems`, to read configuration without building.
            debug = true;
            systems = [ system ];
            imports = [ self.flakeModules.base ];
            perSystem = {
              _module.args.pkgs = pkgs;
              forge = {
                imports = [ forgeModule ];
                enable = true;
              };
            };
          };
    in
    {
      inherit (outputs.allSystems.${system}) config;
      packages = outputs.packages.${system};
    };

  # Check which passes if `failures` (result of `lib.runTests`) is empty,
  # otherwise prints them and fails.
  mkEvalCheck =
    name: failures:
    pkgs.runCommand name
      {
        failures = lib.generators.toPretty { } failures;
        passAsFile = [ "failures" ];
        count = lib.length failures;
      }
      ''
        if [ "$count" != 0 ]; then
          echo "$count failed tests:"
          cat "$failuresPath"
          exit 1
        fi
        touch $out
      '';
}
