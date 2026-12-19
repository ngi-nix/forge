# Tells if a system is a real deployment (default) or is only for trying the
# app: the NixOS VM, tests and the reverse proxy of the container runtime.
{
  app,

  lib,
  ...
}:
{
  options.forge.apps.${app.name}.trial = lib.mkOption {
    type = lib.types.bool;
    internal = true;
    default = false;
    description = ''
      Whether this system is only for trying the app. If enabled, secrets have
      their insecure default values and the reverse proxy uses a self-signed
      certificate. Deployments keep it disabled.
    '';
  };
}
