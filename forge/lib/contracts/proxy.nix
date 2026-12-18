# HTTPS reverse proxy of an endpoint.
#
# An endpoint requests the proxy by setting `request.path`. The proxy is enabled
# if any endpoint of the app requests it, and its app-wide results (e.g. the
# public URL of the app) are in `services.reverseProxy.result`.
#
# Provider: nginx, as the `reverse-proxy` resource in all runtimes
# (`services/reverseProxy.nix`, `services/reverseProxy/modules/nginx.nix`).
{ lib, mkContract }:
mkContract {
  name = "proxy";
  description = "HTTPS reverse proxy";

  request = {
    options = {
      path = lib.mkOption {
        type = lib.types.nullOr (lib.types.strMatching "/.*");
        default = null;
        description = ''
          URL path where the HTTPS reverse proxy serves the endpoint, or
          `null` if the endpoint is not proxied.

          Proxied endpoints are internal: they are not forwarded by the
          container and NixOS VM runtimes, nor opened in the NixOS firewall.
        '';
        example = "/api/";
      };

      stripPrefix = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Whether to strip `path` from the proxied requests
          (eg. `/api/items` is proxied as `/items`).
        '';
        example = true;
      };
    };
  };

  result =
    { request, ... }:
    {
      options = {
        publicUrl = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          readOnly = true;
          default = if request.path == null then null else "@reverseProxy.publicUrl@${request.path}";
          defaultText = lib.literalExpression ''"@reverseProxy.publicUrl@<path>"'';
          description = ''
            Public URL of the endpoint, or `null` if the endpoint is not proxied.

            The value has a placeholder, replaced by the runtime in `process.argv`,
            `process.environment` and in the `configData` files (see
            `services.reverseProxy.result.publicUrl`).
          '';
          example = "https://example.org/api/";
        };
      };
    };
}
