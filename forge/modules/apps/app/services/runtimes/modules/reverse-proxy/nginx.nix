# HTTPS reverse proxy of the app endpoints which set `proxy.path`.
#
# Added to the NixOS configuration of the `reverse-proxy` resource, in the
# container and NixOS runtimes. The ACME module first creates a self-signed
# certificate, then orders a Let's Encrypt certificate for the domain. Systems
# which only try the app (`trial`) keep the self-signed certificate.
{
  app,

  lib,
  ...
}:
{ config, ... }:
let
  cfg = config.forge.apps.${app.name}.reverseProxy;
  inherit (config.forge.apps.${app.name}) trial;

  # Unique per app, nginx variables can't contain `-`.
  portVariable = "$forge_${lib.replaceStrings [ "-" ] [ "_" ] app.name}_request_port";
in
{
  options.forge.apps.${app.name}.reverseProxy = {
    domain = lib.mkOption {
      type = lib.types.str;
      default = "localhost";
      inherit ((import ../../lib/deploy-settings.nix { inherit lib app; })."reverseProxy.domain")
        description
        example
        ;
    };

    publicPort = lib.mkOption {
      type = lib.types.port;
      internal = true;
      default = 443;
      description = ''
        Port of the public URL of the app. The NixOS VM sets the forwarded port
        of the proxy, which is reached on the host.
      '';
    };
  };

  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion = !trial -> cfg.domain != "localhost";
          message = ''
            Set `forge.apps.${app.name}.reverseProxy.domain` to the domain name of ${app.name},
            to get a Let's Encrypt certificate.
          '';
        }
      ];

      # HTTP port redirects to HTTPS, and serves ACME challenges. It is not an
      # endpoint, because the redirect doesn't work with forwarded ports.
      networking.firewall.allowedTCPPorts = [ 80 ];

      services.nginx = {
        enable = true;
        recommendedProxySettings = true;
        # Internal endpoints use component hostnames resolved locally (/etc/hosts in
        # NixOS or Podman DNS in containers), where nginx `resolver` is runtime-specific.
        # TODO simplify to [ "stale_dns_cache" ] once https://github.com/NixOS/nixpkgs/pull/608178 is available
        checkConfig.skips = [
          "default_server_flag"
          "try_files_is_evil_too"
          "proxy_buffering_off"
          "ssl_ecdh_curve"
          "stale_dns_cache"
        ];
        # Port of the request (e.g. ":10443" from a forwarded port), or empty.
        # Only digits, unlike `$http_host`, which can't be validated.
        appendHttpConfig = ''
          map $http_host ${portVariable} {
            "~:(?<port>[0-9]+)$" ":$port";
            default "";
          }
        '';
        # Not the default server, to allow more apps on one machine.
        virtualHosts.${cfg.domain} = {
          enableACME = true;
          forceSSL = true;
          locations = lib.listToAttrs (
            map (
              { serviceName, endpoint, ... }:
              let
                scheme = if endpoint.appProtocol == "https" then "https" else "http";
              in
              lib.nameValuePair endpoint.proxy.path {
                proxyPass =
                  "${scheme}://${serviceName}:${toString endpoint.port}"
                  + lib.optionalString endpoint.proxy.stripPrefix "/";
                proxyWebsockets = true;
                # The recommended headers, but with the port in `Host`, so that apps
                # accept requests from forwarded ports (the `Origin` has the port).
                recommendedProxySettings = false;
                extraConfig = ''
                  proxy_set_header Host $host${portVariable};
                  proxy_set_header X-Real-IP $remote_addr;
                  proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
                  proxy_set_header X-Forwarded-Proto $scheme;
                  proxy_set_header X-Forwarded-Host $host${portVariable};
                  proxy_set_header X-Forwarded-Server $hostname;
                '';
              }
            ) app.services.derived.proxiedEndpoints
          );
        };
      };
    }

    # Keep the self-signed certificate.
    (lib.mkIf trial {
      security.acme.acceptTerms = true;
      systemd.services."acme-order-renew-${cfg.domain}".enable = false;
      systemd.timers."acme-renew-${cfg.domain}".enable = false;
    })
  ];
}
