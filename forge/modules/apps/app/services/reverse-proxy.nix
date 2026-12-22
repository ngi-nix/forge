{
  config,
  lib,

  app,
  ...
}:
let
  # Read-only option with the placeholder of a runtime value `name` (see
  # `runtimes/lib/replace-runtime-values.nix`). Without the reverse proxy, the
  # runtime value is unknown: using it in `process.argv` or
  # `process.environment` is an error in the runtime, and in `configData` files
  # it stays unreplaced.
  mkRuntimeOption =
    {
      name,
      description,
      example,
    }:
    lib.mkOption {
      readOnly = true;
      type = lib.types.str;
      default = "@reverseProxy.${name}@";
      defaultText = lib.literalExpression ''"@reverseProxy.${name}@"'';
      description = description + ''

        The value is a placeholder, replaced by the runtime in `process.argv`,
        `process.environment` and in the `configData` files.
      '';
      inherit example;
    };
in
{
  options = {
    enable = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.bool;
      default = app.services.derived.proxiedEndpoints != [ ];
      defaultText = lib.literalMD "`true` if any endpoint sets `proxy.path`";
      description = ''
        Whether the HTTPS reverse proxy is enabled. It is enabled if any endpoint
        of the service components or resources sets `proxy.path`.

        The proxy runs as the `reverse-proxy` resource.
      '';
    };

    endpoint = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.raw;
      default = config.resource.endpoints.https;
      defaultText = lib.literalMD "HTTPS endpoint of the reverse proxy";
      description = ''
        HTTPS endpoint of the reverse proxy (port 443), if the proxy is enabled.
      '';
    };

    localUrl = lib.mkOption {
      readOnly = true;
      type = lib.types.str;
      default = "https://localhost:${toString config.endpoint.forwardedPort}";
      defaultText = lib.literalExpression ''"https://localhost:<forwarded port>"'';
      description = ''
        Local URL of the app when running in container or in the NixOS VM.
      '';
      example = "https://localhost:10443";
    };

    publicUrl = mkRuntimeOption {
      name = "publicUrl";
      description = ''
        Public URL of the app:

        - Container and NixOS VM: `https://localhost:<forwarded port>`
        - NixOS test: `https://localhost`
        - NixOS deployment: `https://<domain>`
      '';
      example = "https://example.org";
    };

    publicDomain = mkRuntimeOption {
      name = "publicDomain";
      description = ''
        Public domain of the app:

        - Container, NixOS VM and test: `localhost`
        - NixOS deployment: `<domain>` (`forge.apps.<app-name>.reverseProxy.domain`)
      '';
      example = "example.org";
    };

    resource = lib.mkOption {
      internal = true;
      # Not shown with its sub-options in the options browser.
      visible = false;
      readOnly = true;
      type = lib.types.submodule ./resources.nix;
      default = {
        role = "frontend";
        endpoints.https = {
          port = 443;
          appProtocol = "https";
        };
      };
      description = ''
        The `reverse-proxy` resource, added to the enabled resources if the proxy
        is enabled. Runtimes add the NixOS configuration of the proxy to it.
      '';
    };
  };
}
