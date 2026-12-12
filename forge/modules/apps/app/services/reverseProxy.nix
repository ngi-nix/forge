{
  config,
  lib,

  app,
  ...
}:
let
  # Placeholder of a runtime value (see `services.runtimeValues`). Without the
  # reverse proxy, the runtime value is unknown, and its use is an error in the
  # runtime.
  publicValue =
    name: description: example:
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
      # Not shown in the options browser.
      internal = true;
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
      # Not shown in the options browser.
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

    publicUrl = publicValue "publicUrl" ''
      Public URL of the app:

      - Container and NixOS VM: `https://localhost:<forwarded port>`
      - NixOS deployment: `https://<domain>`
    '' "https://example.org";

    publicDomain = publicValue "publicDomain" ''
      Public domain of the app:

      - Container and NixOS VM: `localhost`
      - NixOS deployment: `<domain>` (`forge.apps.<app-name>.reverseProxy.domain`)
    '' "example.org";

    runtimeValues = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.functionTo (lib.types.attrsOf lib.types.str);
      default =
        { domain }:
        lib.optionalAttrs config.enable {
          # The proxy is reached on its forwarded port on "localhost".
          "reverseProxy.publicUrl" = if domain == "localhost" then config.localUrl else "https://${domain}";
          "reverseProxy.publicDomain" = domain;
        };
      defaultText = lib.literalMD "public URL and domain for the domain";
      description = ''
        Runtime values of the public URL and domain, for the domain of the
        runtime (see `services.runtimeValues`).
      '';
    };

    resource = lib.mkOption {
      internal = true;
      # Not shown with its sub-options in the options browser.
      visible = false;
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
