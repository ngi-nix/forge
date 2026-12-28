# Test of SBOM of the `features` app (`.#apps.<name>.sbom`): it describes the
# app and lists packages of its services (`socat`) and of the container
# runtime (`podman-compose`), but not of a NixOS system (`linux` kernel).
{
  pkgs,
  features,
}:
pkgs.runCommand "forge-tests-apps-sbom" { nativeBuildInputs = [ pkgs.jq ]; } ''
  has() {
    jq --exit-status --arg name "$2" 'any(.components[]; .name == $name)' "$1"
  }

  jq --exit-status '.bomFormat == "CycloneDX"' ${features.sbom}
  jq --exit-status '.metadata.component.name == "features"' ${features.sbom}
  for name in socat podman-compose; do
    has ${features.sbom} "$name"
  done
  if has ${features.sbom} linux; then
    echo "App SBOM lists packages of a NixOS system"
    exit 1
  fi

  touch $out
''
