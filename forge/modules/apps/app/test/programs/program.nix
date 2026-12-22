# Test which runs the test script with the app programs
# (`test-programs` output).
#
# `test` is the test configuration (`apps.<name>.test.programs`).
# `programs` is what the build layer built of the programs (`../../../build.nix`).
#
# The script runs in a bash builder, or in a NixOS VM (`test.runner`).
{
  lib,

  app,
  test,
  programs,
  forgeConfig,
  pkgs,
  ...
}:
let
  name = "${app.name}-test";
  packages = [
    programs.shell
  ]
  ++ lib.optional (programs.program != null) programs.program
  ++ test.packages;
in
if test.runner == "bash" then
  pkgs.testers.runCommand {
    inherit name;
    buildInputs = packages;
    script = test.script + "\ntouch $out";
    meta.broken = test.broken;
  }
else
  (pkgs.testers.runNixOSTest {
    inherit name;
    nodes.machine = {
      imports = [ test.nixosConfig ];
      environment.systemPackages = packages;
      system.stateVersion = forgeConfig.forge.nixosStateVersion;
    };
    testScript = ''
      machine.start()
      machine.wait_for_unit("multi-user.target")
      machine.succeed("${pkgs.writeShellScript name ''
        set -euo pipefail
        ${test.script}
      ''}")
    '';
    meta.broken = test.broken;
  }).overrideTestDerivation
    (_: lib.optionalAttrs (!test.sandbox) { __noChroot = true; })
