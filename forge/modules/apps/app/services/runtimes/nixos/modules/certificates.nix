# Certificates of the service components (`certificate` contract), loaded with
# systemd's `LoadCredential`, like secrets.
#
# NixOS deployments load the Let's Encrypt certificate of the app domain (see
# `services/tls/acme.nix`), and restart the components when it is renewed. The
# NixOS VM and tests use the default self-signed certificate.
{
  app,

  lib,
  ...
}:
{ config, ... }:
let
  cfg = config.forge.apps.${app.name};

  componentsWithCertificate = lib.filterAttrs (
    _: component: component.certificate != null
  ) app.services.components;

  acmeDir = "/var/lib/acme/${cfg.domain}";

  acmeUnit = "acme-${cfg.domain}.service";

  componentUnits = map (name: "${name}.service") (lib.attrNames componentsWithCertificate);
in
{
  imports = lib.optional (componentsWithCertificate != { }) (
    import ../../../tls/acme.nix { inherit app lib; }
  );

  config = lib.mkIf (componentsWithCertificate != { }) (
    lib.mkMerge [
      {
        systemd.services = lib.mapAttrs (
          _: component:
          let
            inherit (component.certificate) result;
            files =
              if cfg.useDefaultSecrets then
                {
                  cert = "${result.defaultDir}/${result.certName}";
                  key = "${result.defaultDir}/${result.keyName}";
                }
              else
                {
                  cert = "${acmeDir}/fullchain.pem";
                  key = "${acmeDir}/key.pem";
                };
          in
          {
            serviceConfig.LoadCredential = [
              "${result.certName}:${files.cert}"
              "${result.keyName}:${files.key}"
            ];
          }
          // lib.optionalAttrs (!cfg.useDefaultSecrets) {
            # The ACME module creates a self-signed certificate before it orders one.
            after = [ acmeUnit ];
            wants = [ acmeUnit ];
          }
        ) componentsWithCertificate;
      }

      # Load the renewed certificate.
      (lib.mkIf (!cfg.useDefaultSecrets) {
        security.acme.certs.${cfg.domain}.reloadServices = componentUnits;
      })
    ]
  );
}
