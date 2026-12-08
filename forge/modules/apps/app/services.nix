{
  config,
  specialArgs,
  lib,
  ...
}:
let
  enabledUserResources = lib.filterAttrs (_: resource: resource.enable) config.resources;
in
{
  options = {
    components = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submoduleWith {
          inherit specialArgs;
          modules = [ ./services/components.nix ];
        }
      );
      default = { };
      description = ''
        Services components.

        Each component must have `process.command` set.
      '';
    };

    runtimes = lib.mkOption {
      type = lib.types.submoduleWith {
        inherit specialArgs;
        modules = [ ./services/runtimes.nix ];
      };
      default = { };
      description = "Portable services runtimes.";
    };

    resources = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ./services/resources.nix);
      default = { };
      description = ''
        Resource configuration.

        Resources are shared by all service components.
      '';
      example = lib.literalExpression ''
        {
          database.nixosConfig = { services.postgresql.enable = true; };
          cache.nixosConfig = { services.redis.servers.default.enable = true; };
        }
      '';
    };

    reverseProxy = lib.mkOption {
      # Configured by the endpoints, not shown with its sub-options in the
      # options browser.
      internal = true;
      visible = false;
      type = lib.types.submoduleWith {
        inherit specialArgs;
        modules = [ ./services/reverseProxy.nix ];
      };
      default = { };
      description = "HTTPS reverse proxy of the endpoints which set `proxy.path`.";
    };

    runtimeValues = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.functionTo (lib.types.attrsOf lib.types.str);
      default = config.reverseProxy.runtimeValues;
      defaultText = lib.literalMD "runtime values of the reverse proxy";
      description = ''
        Values known only in the runtime.

        Runtimes replace each `@<name>@` placeholder in `process.argv`,
        `process.environment` and in the `configData` files. Options like
        `reverseProxy.publicUrl` give the placeholders to recipes.
      '';
    };

    result.enabledResources = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.raw;
      default =
        enabledUserResources
        // lib.optionalAttrs config.reverseProxy.enable {
          reverse-proxy = config.reverseProxy.resource;
        };
      description = "Enabled resources, including the reverse proxy, by name.";
    };

    result.proxiedEndpoints = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.raw;
      default = lib.concatLists (
        lib.mapAttrsToList (
          serviceName: service:
          lib.mapAttrsToList (endpointName: endpoint: {
            inherit serviceName endpointName endpoint;
          }) (lib.filterAttrs (_: endpoint: endpoint.proxy.path != null) service.endpoints)
        ) (config.components // enabledUserResources)
      );
      description = ''
        Endpoints proxied by the reverse proxy, as
        `{ serviceName, endpointName, endpoint }`.
      '';
    };

    result.endpoints = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.raw;
      default = lib.mapAttrs (
        _: service:
        lib.sortOn (endpoint: endpoint.port) (
          lib.filter (endpoint: endpoint.proxy.path == null) (lib.attrValues service.endpoints)
        )
      ) (config.components // config.result.enabledResources);
      description = ''
        Endpoints exposed by the service components and enabled resources, by name,
        sorted by port. Endpoints proxied by the reverse proxy are internal, hence
        not included.
      '';
    };
  };
}
