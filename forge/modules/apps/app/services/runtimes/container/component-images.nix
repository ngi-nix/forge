# OCI images of the service components, each running the supervised runner of
# its component.
{
  runtime,
  lib,
  pkgs,

  componentsWithRuntimeValues,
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
        // lib.optionalAttrs (runtime.components ? ${name}) {
          runtimeConfig = runtime.components.${name};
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
