{
  config,
  lib,

  app,
  ...
}:
{
  options = {
    enable = lib.mkOption {
      readOnly = true;
      type = lib.types.bool;
      default = app.services.result.proxiedEndpoints != [ ];
      defaultText = lib.literalMD "`true` if any endpoint sets `proxy.path`";
      description = ''
        Whether the HTTPS reverse proxy is enabled. It is enabled if any endpoint
        of the service components or resources sets `proxy.path`.

        The proxy runs as the `reverse-proxy` resource.
      '';
    };

    endpoint = lib.mkOption {
      readOnly = true;
      type = lib.types.raw;
      default = config.resource.endpoints.https;
      defaultText = lib.literalMD "HTTPS endpoint of the reverse proxy";
      description = ''
        HTTPS endpoint of the reverse proxy (port 443), if the proxy is enabled.
        For example, to show the application URL in the `usage` text:
        `https://localhost:''${toString app.services.reverseProxy.endpoint.forwardedPort}`.
      '';
    };

    resource = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.submodule ./resources.nix;
      default = {
        endpoints.https = {
          port = 443;
          appProtocol = "https";
        };
        nixosConfig = import ./reverseProxy/modules/nginx.nix { inherit app lib; };
      };
      description = ''
        The `reverse-proxy` resource, added to the enabled resources if the proxy
        is enabled.
      '';
    };
  };
}
