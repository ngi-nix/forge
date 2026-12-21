# Script which builds the images and runs the app in containers with
# podman-compose (`run-container`).
{
  runtime,
  forgeConfig,
  lib,
  pkgs,

  app,
  componentsWithSecrets,
  images,
  defaultSecretsWarning,
  ...
}@args:
let
  composeFile = import ./compose.nix args;

  cacheDir = "\${XDG_CACHE_HOME:-$HOME/.cache}/ngi-forge/${
    lib.substring 0 8 (lib.hashString "md5" forgeConfig.forge.repositoryUrl)
  }";

  imageTar = name: tag: "$CACHE_DIR/${app.name}-${name}-${tag}.tar";

  build-oci-images = pkgs.writeShellScriptBin "build-oci-images" (
    ''
      set -euo pipefail
      CACHE_DIR="${cacheDir}"
      mkdir -p "$CACHE_DIR"
    ''
    + lib.concatMapAttrsStringSep "\n" (name: image: ''
      IMAGE_TAR="${imageTar name image.tag}"
      if [ ! -f "$IMAGE_TAR" ]; then
        printf "Creating container image %s ... " "$IMAGE_TAR"
        ${image.copyToArchive "$IMAGE_TAR"}
        echo "done."
      else
        echo "Image already exists in cache: $IMAGE_TAR"
      fi
    '') images
  );

  compose-file = pkgs.runCommand "compose-file" { } ''
    install -D ${composeFile} $out/${app.name}/compose.yaml
  '';

  run-podman = pkgs.writeShellScriptBin "run-podman" ''
    set -euo pipefail
    CACHE_DIR="${cacheDir}"
    ${lib.getExe build-oci-images}

    ${lib.concatMapAttrsStringSep "\n" (name: image: ''
      podman load --quiet < "${imageTar name image.tag}"
      podman tag ${app.name}-${name}:${image.tag} ${app.name}-${name}:latest
    '') images}

    ${lib.getExe pkgs.podman-compose} \
      -f ${compose-file}/${app.name}/compose.yaml \
      ''${COMPOSE_OVERRIDE_FILE:+-f "$COMPOSE_OVERRIDE_FILE"} \
      up --force-recreate --remove-orphans "$@"
  '';

  run-container = pkgs.writeShellScriptBin "run-container" ''
    ${lib.getExe run-podman} "$@"
  '';
in
lib.warnIf (runtime.useDefaultSecrets && componentsWithSecrets != { }) defaultSecretsWarning
  pkgs.symlinkJoin
  {
    name = "run-container";
    paths = [
      build-oci-images
      compose-file
      run-podman
      run-container
    ];
    meta.mainProgram = "run-container";
  }
