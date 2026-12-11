{
  config,
  lib,

  app,
  pkgs,
  specialArgs,
  ...
}@args:
let
  # The reverse proxy is a resource which depends on the components. It is in
  # `app.services.result.enabledResources` only if it is enabled.
  isReverseProxy = name: name == "reverse-proxy";

  # Generated secrets of a component are stored in its `<component>-secrets`
  # volume, in `secretsDir` as in the NixOS runtime.
  inherit (import ./lib/secrets.nix { inherit lib app; })
    componentsWithSecrets
    secretsDir
    defaultSecretsWarning
    ;

  # On container start, generate missing secrets in `secretsDir`, but only if
  # `CREDENTIALS_DIRECTORY` is set to it (see `useDefaultSecrets`).
  generateSecrets =
    serviceName: service:
    lib.optionalString (service.secrets != { }) ''
      if [ "''${CREDENTIALS_DIRECTORY:-}" = ${secretsDir serviceName} ]; then
        ${lib.concatMapAttrsStringSep "\n" (
          secretName: secret:
          import ./lib/generate-secret.nix {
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
    import ./lib/replace-runtime-values.nix {
      inherit lib pkgs;
      values = app.services.runtimeValues { domain = "localhost"; };
    }
  ) app.services.components;

  runners = lib.mapAttrs (
    serviceName: service:
    import ./lib/mk-service-runner.nix {
      inherit lib pkgs service;
      name = "${app.name}-${serviceName}";
      setup = config.components.${serviceName}.setup or "";
      generateSecrets = generateSecrets serviceName service;
      supervise = true;
    }
  ) componentsWithRuntimeValues;

  # Arguments of the files in `container/`, which build the `result` options.
  containerArgs = args // {
    inherit
      componentsWithRuntimeValues
      componentsWithSecrets
      defaultSecretsWarning
      isReverseProxy
      runners
      secretsDir
      ;
  };
in
{
  options = {
    enable = lib.mkEnableOption "the container runtime";

    useDefaultSecrets = lib.mkOption {
      type = lib.types.bool;
      internal = true;
      default = false;
      description = ''
        Whether to use the insecure default values of the secrets instead of
        generated ones (generated on the first start of each container, in its
        `<component>-secrets` volume).
      '';
    };

    components = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submoduleWith {
          inherit specialArgs;
          modules = [
            {
              options = {
                setup = lib.mkOption {
                  type = lib.types.lines;
                  default = "";
                  description = ''
                    Script to run once at container startup, before the service.
                    Use this option for one-off system preparation steps.
                  '';
                  example = ''
                    # bash
                    echo "Creating directory structure ..."
                    mkdir --parents /var/lib/myservice/config /var/lib/myservice/db
                  '';
                };

                packages = lib.mkOption {
                  type = lib.types.listOf lib.types.package;
                  default = [ ];
                  description = ''
                    List of packages available in the container.

                    Use this option to add packages required by setup script.
                  '';
                  example = lib.literalExpression "[ pkgs.curl ]";
                };
              };
            }
          ];
        }
      );
      default = { };
      description = "Container runtime configuration of the service components, by name.";
    };

    resources = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options.nixosConfig = lib.mkOption {
            type = lib.types.deferredModule;
            default = { };
            description = ''
              NixOS configuration of the resource, specific to the container runtime.

              See the list of available
              [NixOS options](https://search.nixos.org/options) .
            '';
            example = lib.literalExpression ''
              {
                services.postgresql.enableTCPIP = true;
                services.postgresql.authentication = '''
                  local all all trust
                  host all all 0.0.0.0/0 trust
                  host all all ::0/0 trust
                ''';
              }
            '';
          };
        }
      );
      default = { };
      description = "Container runtime configuration of the resources, by name.";
    };

    result = {
      build = lib.mkOption {
        internal = true;
        readOnly = true;
        type = lib.types.package;
        description = "Script which builds the images and runs the app in containers (`container` output).";
      };

      componentImages = lib.mkOption {
        internal = true;
        readOnly = true;
        type = with lib.types; lazyAttrsOf (attrsOf anything);
        description = "OCI images of the service components, by name.";
      };

      resourceImages = lib.mkOption {
        internal = true;
        readOnly = true;
        type = with lib.types; lazyAttrsOf (attrsOf anything);
        description = "NixOS based OCI images of the enabled resources, by name.";
      };

      images = lib.mkOption {
        internal = true;
        readOnly = true;
        type = with lib.types; lazyAttrsOf (attrsOf anything);
        description = "OCI images of the service components and of the enabled resources, by name.";
      };

      serviceRunners = lib.mkOption {
        internal = true;
        readOnly = true;
        type = with lib.types; lazyAttrsOf package;
        description = "Bubblewrap-sandboxed runners of the service components, by name (`services` output).";
      };

      # HACK:
      # Prevent toJSON from attempting to convert the results, which contain
      # whole NixOS evaluations (`resourceImages`).
      __toString = lib.mkOption {
        internal = true;
        readOnly = true;
        type = with lib.types; functionTo str;
        default = self: "container";
      };
    };
  };

  config.result = {
    build = import ./container/build.nix containerArgs;
    componentImages = import ./container/component-images.nix containerArgs;
    resourceImages = import ./container/resource-images.nix containerArgs;
    images = config.result.componentImages // config.result.resourceImages;
    serviceRunners = import ./container/service-runners.nix containerArgs;
  };
}
