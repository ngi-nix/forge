# Test of the SBOM of a package (`.#pkgs.<name>.sbom`): it describes the
# package and lists its runtime dependencies, but not its build tools.
#
# `sbom-test` program runs `hello` (runtime dependency). `jq` is used only in
# the build (build tool).
{
  lib,
  pkgs,
  testLib,
}:
let
  forge = testLib.evalForge (
    { pkgs, ... }:
    {
      pkgs.sbom-test = {
        version = "1.0.0";
        description = "Test package of Forge SBOM.";
        homePage = "https://example.org/sbom-test";
        license = lib.licenses.mit;
        mainProgram = "sbom-test";
        source.path = pkgs.emptyDirectory;
        build = {
          builders.standard.enable = true;
          phases = {
            build.packages.build.host = [ pkgs.jq ];
            install.script.main = ''
              jq --null-input '{ }' > /dev/null
              mkdir -p $out/bin
              cat > $out/bin/sbom-test <<EOF
              #!${pkgs.runtimeShell}
              exec ${lib.getExe pkgs.hello}
              EOF
              chmod +x $out/bin/sbom-test
            '';
          };
        };
      };
    }
  );

  sbom = forge.packages."pkgs.sbom-test".sbom;
in
pkgs.runCommand "forge-tests-pkgs-sbom" { nativeBuildInputs = [ pkgs.jq ]; } ''
  jq --exit-status '.bomFormat == "CycloneDX"' ${sbom}
  jq --exit-status '.metadata.component | .name == "sbom-test" and .version == "1.0.0"' ${sbom}
  jq --exit-status 'any(.components[]; .name == "hello")' ${sbom}
  jq --exit-status 'all(.components[]; .name != "jq")' ${sbom}
  touch $out
''
