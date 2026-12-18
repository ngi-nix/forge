# Let's Encrypt certificate of the app domain, provider of the `certificate`
# contract (see `forge/lib/contracts/certificate.nix`) and of the certificate of
# the reverse proxy.
#
# The ACME module first creates a self-signed certificate, then orders a Let's
# Encrypt certificate for the domain. Containers, the NixOS VM and tests keep the
# self-signed certificate (`tls.orderCertificate = false`).
#
# Imported by the reverse proxy (`reverseProxy/modules/nginx.nix`) and by the
# NixOS runtime, if a service component requests a certificate.
{
  app,

  lib,
  ...
}:
{ config, ... }:
let
  cfg = config.forge.apps.${app.name};
in
{
  # Imported once, by the reverse proxy and the NixOS runtime.
  key = "forge-apps-${app.name}-tls-acme";

  imports = [
    (lib.mkRenamedOptionModule
      [ "forge" "apps" app.name "reverseProxy" "domain" ]
      [ "forge" "apps" app.name "domain" ]
    )
  ];

  options.forge.apps.${app.name} = {
    domain = lib.mkOption {
      type = lib.types.str;
      default = "localhost";
      description = ''
        Domain name of the app, with a DNS record pointing to the server.
        A Let's Encrypt certificate is ordered for it.
      '';
      example = "${app.name}.example.org";
    };

    tls.orderCertificate = lib.mkOption {
      type = lib.types.bool;
      internal = true;
      default = true;
      description = ''
        Whether to order a Let's Encrypt certificate. Otherwise, a self-signed
        certificate is used (e.g. in containers, in the NixOS VM and in tests).
      '';
    };
  };

  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion = cfg.tls.orderCertificate -> cfg.domain != "localhost";
          message = ''
            Set `forge.apps.${app.name}.domain` to the domain name of ${app.name},
            to get a Let's Encrypt certificate.
          '';
        }
      ];

      # HTTP port serves ACME challenges (and redirects to HTTPS with the
      # reverse proxy). It is not an endpoint, because the redirect doesn't work
      # with forwarded ports.
      networking.firewall.allowedTCPPorts = [ 80 ];
    }

    # Without the reverse proxy, the ACME client serves the challenges.
    (lib.mkIf (!app.services.reverseProxy.result.enable) {
      security.acme.certs.${cfg.domain}.listenHTTP = ":80";
    })

    # Keep the self-signed certificate.
    (lib.mkIf (!cfg.tls.orderCertificate) {
      security.acme.acceptTerms = true;
      systemd.services."acme-order-renew-${cfg.domain}".enable = false;
      systemd.timers."acme-renew-${cfg.domain}".enable = false;
    })
  ];
}
