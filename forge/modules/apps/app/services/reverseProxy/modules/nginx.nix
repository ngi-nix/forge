# HTTPS reverse proxy of the app endpoints which set `proxy.request.path`.
#
# Used as NixOS configuration of the `reverse-proxy` resource, in the container
# and NixOS runtimes. The certificate of the app domain is provided by
# `../../tls/acme.nix`.
{
  app,

  lib,
  ...
}:
{ config, ... }:
let
  inherit (config.forge.apps.${app.name}) domain;

  # Unique per app, nginx variables can't contain `-`.
  portVariable = "$forge_${lib.replaceStrings [ "-" ] [ "_" ] app.name}_request_port";
in
{
  imports = [ (import ../../tls/acme.nix { inherit app lib; }) ];

  options.forge.apps.${app.name}.reverseProxy = {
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

  config = {
    services.nginx = {
      enable = true;
      recommendedProxySettings = true;
      # Port of the request (e.g. ":10443" from a forwarded port), or empty.
      # Only digits, unlike `$http_host`, which can't be validated.
      appendHttpConfig = ''
        map $http_host ${portVariable} {
          "~:(?<port>[0-9]+)$" ":$port";
          default "";
        }
      '';
      # Not the default server, to allow more apps on one machine.
      virtualHosts.${domain} = {
        enableACME = true;
        forceSSL = true;
        locations = lib.listToAttrs (
          map (
            { serviceName, endpoint, ... }:
            let
              scheme = if endpoint.appProtocol == "https" then "https" else "http";
            in
            lib.nameValuePair endpoint.proxy.request.path {
              proxyPass =
                "${scheme}://${serviceName}:${toString endpoint.port}"
                + lib.optionalString endpoint.proxy.request.stripPrefix "/";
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
          ) app.services.result.proxiedEndpoints
        );
      };
    };
  };
}
