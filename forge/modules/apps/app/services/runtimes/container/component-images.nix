# OCI images of the service components, each running the supervised runner of
# its component.
{
  config,
  lib,
  pkgs,

  componentsWithRuntimeValues,
  imageName,
  runners,
  ...
}@args:
lib.mapAttrs (
  name: service:
  let
    stream = pkgs.dockerTools.streamLayeredImage (
      import ./component-image.nix (
        {
          inherit service;
          serviceName = name;
          runner = runners.${name};
        }
        // args
        # After `args`, which has the function `imageName`.
        // {
          imageName = imageName name;
        }
        // lib.optionalAttrs (config.components ? ${name}) {
          runtimeConfig = config.components.${name};
        }
      )
    );
  in
  {
    inherit stream;
    tag = stream.imageTag;
    copyToArchive = tar: "${stream} 2>/dev/null > ${tar}";
  }
) componentsWithRuntimeValues
