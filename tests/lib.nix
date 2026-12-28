# Helpers of Forge tests.
{
  self,
  lib,
  pkgs,
  system,
}:
let
  # Evaluates a separate Forge instance with `forgeModule` (recipes), like a
  # Forge provider does. Returns its `config`, flake `packages`, and `unfree`
  # packages (`legacyPackages.unfree`).
  #
  # With `importNixpkgs`, Forge imports Nixpkgs itself, with its own
  # configuration (eg. `forge.allowUnfree`). Otherwise it uses packages of this
  # flake, to not import Nixpkgs again.
  mkForge =
    { importNixpkgs }:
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
              _module.args = lib.optionalAttrs (!importNixpkgs) { inherit pkgs; };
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
      inherit (outputs.legacyPackages.${system}) unfree;
    };
in
{
  evalForge = mkForge { importNixpkgs = false; };

  # Like `evalForge`, with Nixpkgs imported by Forge.
  evalForgeWithNixpkgs = mkForge { importNixpkgs = true; };

  # Forge configuration for UI (`forge-config.json`), as built by Forge.
  inherit (self.lib) toUiConfig;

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
