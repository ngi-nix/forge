{
  config,
  specialArgs,
  forge-lib,
  lib,
  ...
}:
let
  enabledUserResources = lib.filterAttrs (_: resource: resource.enable) config.resources;

  componentNames = lib.attrNames config.components;
in
{
  imports = [ ./services/databases/postgresql.nix ];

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
      type = lib.types.attrsOf (
        lib.types.submoduleWith {
          specialArgs = { inherit forge-lib; };
          modules = [ ./services/resources.nix ];
        }
      );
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

    databases = lib.mkOption {
      type = lib.types.attrsOf (
        forge-lib.contracts.database.type {
          specialArgs.defaultOwner =
            if lib.length componentNames == 1 then
              lib.head componentNames
            else
              throw "Set `request.owner` of the database to one of the service components: ${lib.concatStringsSep ", " componentNames}.";
        }
      );
      default = { };
      description = ''
        Databases of the app, requested with the `database` contract.

        Each database has its own user, named after the owner component. All
        databases of the same engine are in one server, the `postgresql` resource.
        Read the connection details in `result` (e.g. `result.url`).

        Names of databases can contain only letters, digits, `_` and `-`.
      '';
      example = lib.literalExpression ''
        {
          my-service.request.type = "postgresql";
        }
      '';
    };

    reverseProxy = lib.mkOption {
      type = lib.types.submoduleWith {
        inherit specialArgs;
        modules = [ ./services/reverseProxy.nix ];
      };
      default = { };
      description = "HTTPS reverse proxy of the endpoints which set `proxy.request.path`.";
    };

    runtimeValues = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.functionTo (lib.types.attrsOf lib.types.str);
      default =
        { runtime, ... }@args:
        config.reverseProxy.runtimeValues args // config.result.postgresql.runtimeValues runtime;
      defaultText = lib.literalMD "runtime values of the reverse proxy and of the databases";
      description = ''
        Values known only in the runtime, for the runtime (`nixos` or `container`),
        the domain and the port where the reverse proxy is reached.

        Runtimes replace each `@<name>@` placeholder in `process.argv`,
        `process.environment` and in the `configData` files. Options like
        `reverseProxy.result.publicUrl` or `databases.<name>.result.url` give the
        placeholders to recipes.
      '';
    };

    result.enabledResources = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.raw;
      default =
        enabledUserResources
        // config.result.postgresql.resources
        // lib.optionalAttrs config.reverseProxy.result.enable {
          reverse-proxy = config.reverseProxy.resource;
        };
      description = "Enabled resources, including the reverse proxy and the database servers, by name.";
    };

    result.tls.enable = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.bool;
      default =
        config.reverseProxy.result.enable
        || lib.any (component: component.certificate != null) (lib.attrValues config.components);
      description = ''
        Whether the app uses a certificate of its domain, for the reverse proxy or
        for a service component (`components.<name>.certificate`).
      '';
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
          }) (lib.filterAttrs (_: endpoint: endpoint.proxy.request.path != null) service.endpoints)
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
          lib.filter (endpoint: endpoint.proxy.request.path == null) (lib.attrValues service.endpoints)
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
