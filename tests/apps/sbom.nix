# Test of SBOMs of the `features` app.
#
# - App SBOM (`.#apps.<name>.sbom`): it describes the app and lists packages
#   of its services (`socat`) and of the container runtime (`podman-compose`),
#   but not of a NixOS system (`linux` kernel).
# - Deployment SBOM (`forge.lib.deploy.sbom`, used by the deployment
#   flake.nix): it lists packages of the deployed NixOS system (`linux`) with
#   the app module (`socat`, `redis` enabled by `nixosConfig` of a resource,
#   `nginx` of the reverse proxy), but not of the container runtime.
{
  lib,
  pkgs,
  self,
  system,
  features,
}:
let
  deployedSystem = self.inputs.nixpkgs.lib.nixosSystem {
    inherit system;
    modules = [
      (import ./deployment-module.nix { inherit features; })
      {
        system.stateVersion = lib.trivial.release;
        # Minimal bootable system.
        fileSystems."/" = {
          device = "/dev/sda1";
          fsType = "ext4";
        };
        boot.loader.grub.enable = false;
      }
    ];
  };

  deploymentSbom = self.lib.deploy.sbom deployedSystem;
in
pkgs.runCommand "forge-tests-apps-sbom" { nativeBuildInputs = [ pkgs.jq ]; } ''
  has() {
    jq --exit-status --arg name "$2" 'any(.components[]; .name == $name)' "$1"
  }

  # App SBOM
  jq --exit-status '.bomFormat == "CycloneDX"' ${features.sbom}
  jq --exit-status '.metadata.component.name == "features"' ${features.sbom}
  for name in socat podman-compose; do
    has ${features.sbom} "$name"
  done
  if has ${features.sbom} linux; then
    echo "App SBOM lists packages of a NixOS system"
    exit 1
  fi

  # Deployment SBOM
  jq --exit-status '.bomFormat == "CycloneDX"' ${deploymentSbom}
  for name in linux socat redis nginx; do
    has ${deploymentSbom} "$name"
  done
  if has ${deploymentSbom} podman-compose; then
    echo "Deployment SBOM lists packages of the container runtime"
    exit 1
  fi

  touch $out
''
