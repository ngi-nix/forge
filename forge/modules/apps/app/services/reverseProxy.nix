# Provider of the `proxy` contract (see `forge/lib/contracts/proxy.nix`).
#
# Endpoints request the proxy with `endpoints.<name>.proxy.request`. The
# app-wide results are in `result`, read by recipes.
{
  config,
  forge-lib,
  lib,

  app,
  ...
}:
let
  # Read-only option with the placeholder of a runtime value `name` (see
  # `services.runtimeValues`). Without the reverse proxy, the runtime value is
  # unknown: its use in `process.argv` and `process.environment` is an error in
  # the runtime, and it stays unreplaced in the `configData` files.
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

  cfg = config;

  result =
    { config, ... }:
    {
      options = {
        enable = lib.mkOption {
          # Not shown in the options browser.
          internal = true;
          readOnly = true;
          type = lib.types.bool;
          default = app.services.result.proxiedEndpoints != [ ];
          defaultText = lib.literalMD "`true` if any endpoint sets `proxy.request.path`";
          description = ''
            Whether the HTTPS reverse proxy is enabled. It is enabled if any endpoint
            of the service components or resources sets `proxy.request.path`.

            The proxy runs as the `reverse-proxy` resource.
          '';
        };

        endpoint = lib.mkOption {
          # Not shown in the options browser.
          internal = true;
          readOnly = true;
          type = lib.types.raw;
          default = cfg.resource.endpoints.https;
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
            - NixOS deployment: `<domain>` (`forge.apps.<app-name>.domain`)
          '';
          example = "example.org";
        };
      };
    };
in
{
  options = {
    result = lib.mkOption {
      # Set only by forge, recipes read it.
      readOnly = true;
      type = lib.types.submodule result;
      default = { };
      defaultText = lib.literalMD "provided by forge";
      description = "Result of the HTTPS reverse proxy, provided by forge. Read-only.";
    };

    runtimeValues = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.functionTo (lib.types.attrsOf lib.types.str);
      default =
        { domain, port, ... }:
        lib.optionalAttrs config.result.enable {
          "reverseProxy.publicUrl" =
            "https://${domain}" + lib.optionalString (port != 443) ":${toString port}";
          "reverseProxy.publicDomain" = domain;
        };
      defaultText = lib.literalMD "public URL and domain for the domain and port";
      description = ''
        Runtime values of the public URL and domain, for the domain and the port
        where the proxy is reached in the runtime (see `services.runtimeValues`).
      '';
    };

    resource = lib.mkOption {
      internal = true;
      # Not shown with its sub-options in the options browser.
      visible = false;
      readOnly = true;
      type = lib.types.submoduleWith {
        specialArgs = { inherit forge-lib; };
        modules = [ ./resources.nix ];
      };
      default = {
        role = "frontend";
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
