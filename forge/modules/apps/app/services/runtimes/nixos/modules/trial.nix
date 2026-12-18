# Systems which try the app, the NixOS VM and tests, use the insecure default
# values of the secrets and a self-signed certificate of the app domain.
{
  app,

  lib,
  ...
}:
{
  forge.apps.${app.name} = {
    useDefaultSecrets = true;
  }
  // lib.optionalAttrs app.services.result.tls.enable {
    tls.orderCertificate = false;
  };
}
