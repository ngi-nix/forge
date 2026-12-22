# Builds what the container runtime produces for an app: images, the script
# which runs them, and sandboxed runners of service components.
#
# `runtime` is the container runtime configuration
# (`apps.<name>.services.runtimes.container`).
#
# If `trial` is true, it is built for trying the app: secrets have their
# insecure default values and the reverse proxy uses a self-signed certificate.
# Otherwise, secrets are generated on the first start of each container.
{
  runtime,
  trial,
  lib,

  app,
  pkgs,
  ...
}@args:
let
  # Generated secrets of a component are stored in its `<component>-secrets`
  # volume, in `secretsDir` as in the NixOS runtime.
  inherit (import ../lib/secrets.nix { inherit lib app; })
    componentsWithSecrets
    secretsDir
    defaultSecretsWarning
    ;

  # On container start, generate missing secrets in `secretsDir`, but only if
  # `CREDENTIALS_DIRECTORY` is set to it (not in trial, see `compose.nix`).
  generateSecrets =
    serviceName: service:
    lib.optionalString (service.secrets != { }) ''
      if [ "''${CREDENTIALS_DIRECTORY:-}" = ${secretsDir serviceName} ]; then
        ${lib.concatMapAttrsStringSep "\n" (
          secretName: secret:
          import ../lib/generate-secret.nix {
            inherit secret;
            file = "${secretsDir serviceName}/${secretName}";
          }
        ) service.secrets}
      fi
    '';

  # Components with the runtime values, e.g. the public URL of the reverse proxy,
  # reached on its forwarded port.
  componentsWithRuntimeValues = lib.mapAttrs (
    _:
    import ../lib/replace-runtime-values.nix {
      inherit lib pkgs app;
      domain = "localhost";
      port = app.services.reverseProxy.endpoint.forwardedPort;
    }
  ) app.services.components;

  runners = lib.mapAttrs (
    serviceName: service:
    import ../lib/mk-service-runner.nix {
      inherit lib pkgs service;
      name = "${app.name}-${serviceName}";
      setup = runtime.components.${serviceName}.setup or "";
      generateSecrets = generateSecrets serviceName service;
      supervise = true;
    }
  ) componentsWithRuntimeValues;

  # Arguments shared by other files in this directory.
  containerArgs = args // {
    inherit
      componentsWithRuntimeValues
      componentsWithSecrets
      defaultSecretsWarning
      images
      runners
      secretsDir
      ;
  };

  componentImages = import ./component-images.nix containerArgs;
  resourceImages = import ./resource-images.nix containerArgs;
  images = componentImages // resourceImages;
in
{
  inherit componentImages resourceImages images;
  runContainer = import ./run-container.nix containerArgs;
  sandboxRunners = import ./sandbox-runners.nix containerArgs;
}
