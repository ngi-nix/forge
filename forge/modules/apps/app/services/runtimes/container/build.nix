# Script which builds the images and runs the app in containers with
# podman-compose (`run-container`).
{
  config,
  forgeConfig,
  lib,
  pkgs,

  app,
  componentsWithSecrets,
  configOverrideDir,
  defaultSecretsWarning,
  imageName,
  ...
}@args:
let
  composeFile = import ./compose.nix args;

  # This is a separate file because it needs `FORGE_CONFIG_DIR`. Thus,
  # `compose.yaml` can start without this variable.
  configComposeFile = pkgs.writeText "${app.name}-compose-config.yaml" (
    lib.generators.toYAML { } {
      services = lib.genAttrs (lib.attrNames app.services.components) (name: {
        volumes = [ "\${FORGE_CONFIG_DIR}/${name}:${configOverrideDir}:ro,z" ];
      });
    }
  );

  cacheDir = "\${XDG_CACHE_HOME:-$HOME/.cache}/ngi-forge/${
    lib.substring 0 8 (lib.hashString "md5" forgeConfig.forge.repositoryUrl)
  }";

  imageTar = name: tag: "$CACHE_DIR/${imageName name}-${tag}.tar";

  build-oci-images = pkgs.writeShellScriptBin "build-oci-images" (
    ''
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
    '') config.result.images
  );

  compose-file = pkgs.runCommand "compose-file" { } ''
    install -D ${composeFile} $out/${app.name}/compose.yaml
    install -D ${configComposeFile} $out/${app.name}/compose.config.yaml
  '';

  # Loads the images into podman with the tag `latest`, thus
  # `podman run localhost/<image>:latest` works.
  load-oci-images = pkgs.writeShellScriptBin "load-oci-images" ''
    CACHE_DIR="${cacheDir}"
    ${lib.getExe build-oci-images}

    ${lib.concatMapAttrsStringSep "\n" (name: image: ''
      podman load --quiet < "${imageTar name image.tag}"
      podman tag ${imageName name}:${image.tag} ${imageName name}:latest
    '') config.result.images}
  '';

  run-podman = pkgs.writeShellScriptBin "run-podman" ''
    CACHE_DIR="${cacheDir}"
    ${lib.getExe load-oci-images}

    # Compose resolves a relative path from the directory of its file.
    FORGE_CONFIG_DIR="$(${lib.getExe' pkgs.coreutils "realpath"} --canonicalize-missing \
      "''${FORGE_CONFIG_DIR:-$CACHE_DIR/config/${app.name}}")"
    export FORGE_CONFIG_DIR
    mkdir -p ${
      lib.concatMapStringsSep " " (name: ''"$FORGE_CONFIG_DIR"/${lib.escapeShellArg name}'') (
        lib.attrNames app.services.components
      )
    }

    ${lib.getExe pkgs.podman-compose} \
      -f ${compose-file}/${app.name}/compose.yaml \
      -f ${compose-file}/${app.name}/compose.config.yaml \
      ''${COMPOSE_OVERRIDE_FILE:+-f "$COMPOSE_OVERRIDE_FILE"} \
      up --force-recreate --remove-orphans "$@"
  '';

  run-container = pkgs.writeShellScriptBin "run-container" ''
    ${lib.getExe run-podman} "$@"
  '';
in
lib.warnIf (config.useDefaultSecrets && componentsWithSecrets != { }) defaultSecretsWarning
  pkgs.symlinkJoin
  {
    name = "run-container";
    paths = [
      build-oci-images
      load-oci-images
      compose-file
      run-podman
      run-container
    ];
    meta.mainProgram = "run-container";
    # `nix run .#apps.<app>.container.load` loads the images and does not
    # start them.
    passthru.load = load-oci-images;
  }
