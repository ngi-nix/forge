# Secrets of the service components, the same in all runtimes.
{
  lib,
  app,
}:
{
  # Components which have secrets.
  componentsWithSecrets = lib.filterAttrs (
    _: component: component.secrets != { }
  ) app.services.components;

  # Directory of the generated secrets of a component.
  secretsDir = componentName: "/var/lib/forge/secrets/${app.name}/${componentName}";

  # Warning shown where the insecure default values of the secrets are used.
  defaultSecretsWarning = "apps.${app.name} configuration is using insecure default secrets. Don't use in production!";
}
