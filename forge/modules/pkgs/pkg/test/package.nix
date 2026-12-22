# Test which runs the test script with the package (`test` passthru of the
# package).
#
# `test` is the test configuration (`pkgs.<name>.test`).
# `finalAttrs` are the final attributes of the package derivation.
#
# The script runs in a bash builder, or in a NixOS VM (`test.runner`).
{
  lib,

  test,
  finalAttrs,
  forgeConfig,
  pkgs,
  ...
}:
let
  name = "${finalAttrs.pname}-test";
  packages = [ finalAttrs.finalPackage ] ++ test.packages;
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
