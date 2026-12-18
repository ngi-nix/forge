# Secrets of the service components, loaded with systemd's `LoadCredential`.
#
# Each secret is a NixOS option, which deployments can set to a secret file,
# e.g. from agenix or sops-nix. Otherwise, the secret is generated with its
# `generator` on first boot. The NixOS VM and tests use default secrets.
{
  app,

  lib,
  ...
}:
{ config, ... }:
let
  cfg = config.forge.apps.${app.name};

  componentsWithSecrets = lib.filterAttrs (
    _: component: component.secrets != { }
  ) app.services.components;

  secretsDir = "/var/lib/forge/secrets/${app.name}";

  generatedFile = componentName: secret: "${secretsDir}/${componentName}/${secret.result.name}";

  # A secret is not set if its option still points to the generated file,
  # i.e. it is not set to a secrets manager file.
  isNotSet =
    componentName: secret:
    cfg.secrets.${componentName}.${secret.result.name} == generatedFile componentName secret;

  # A secret is generated if it is not set and default secrets are not used.
  isGenerated = componentName: secret: !cfg.useDefaultSecrets && isNotSet componentName secret;

  # File with the secret. Default secret files are in the Nix store, hence not
  # allowed in the secret options.
  secretFile =
    componentName: secret:
    if cfg.useDefaultSecrets && isNotSet componentName secret then
      secret.result.defaultFile
    else
      cfg.secrets.${componentName}.${secret.result.name};

  # Generated secrets of all components, as `{ componentName, secret }`.
  generatedSecrets = lib.concatLists (
    lib.mapAttrsToList (
      componentName: component:
      map (secret: { inherit componentName secret; }) (
        lib.filter (isGenerated componentName) (lib.attrValues component.secrets)
      )
    ) componentsWithSecrets
  );

  # Units of the components which use generated secrets.
  generatedSecretsUnits = lib.unique (map (s: s.componentName + ".service") generatedSecrets);
in
{
  options.forge.apps.${app.name} = {
    secrets = lib.mapAttrs (
      componentName: component:
      lib.mapAttrs (
        secretName: secret:
        lib.mkOption {
          type = lib.types.externalPath;
          default = generatedFile componentName secret;
          defaultText = lib.literalMD "`${secretsDir}/${componentName}/${secretName}`, generated on first boot";
          description = ''
            Absolute path to the file with the `${secretName}` secret of the `${componentName}` service.

            > [!WARNING]
            > Application secrets are generated on the target machine on its first start.
            > For production, manage the secrets with a secrets management tool, such as `agenix` or `sops-nix`.
          '';
          example = "/run/agenix/${app.name}-${secretName}";
        }
      ) component.secrets
    ) componentsWithSecrets;

    useDefaultSecrets = lib.mkOption {
      type = lib.types.bool;
      internal = true;
      default = false;
      description = ''
        Whether to use the insecure default values of the secrets instead of
        generated ones (e.g. in the NixOS VM and in tests).
      '';
    };
  };

  config = {
    warnings = lib.optional (
      cfg.useDefaultSecrets && componentsWithSecrets != { }
    ) "app.${app.name} configuration is using insecure default secrets. Don't use in production!";

    systemd.services = lib.mkMerge [
      (lib.mapAttrs (componentName: component: {
        serviceConfig.LoadCredential = lib.mapAttrsToList (
          secretName: secret: "${secretName}:${secretFile componentName secret}"
        ) component.secrets;
      }) componentsWithSecrets)

      # Generate the secrets which do not exist yet. Existing secrets are kept.
      {
        "${app.name}-generate-secrets" = lib.mkIf (generatedSecrets != [ ]) {
          description = "Generate secrets of ${app.name}.";
          wantedBy = [ "multi-user.target" ];
          before = generatedSecretsUnits;
          requiredBy = generatedSecretsUnits;
          script = lib.concatMapStringsSep "\n" (
            { componentName, secret }:
            import ../../lib/generateSecret.nix {
              inherit secret;
              file = generatedFile componentName secret;
            }
          ) generatedSecrets;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
        };
      }
    ];
  };
}
