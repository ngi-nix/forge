{
  config,
  specialArgs,
  lib,

  app,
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
      type = lib.types.submoduleWith {
        inherit specialArgs;
        modules = [ ./services/reverse-proxy.nix ];
      };
      default = { };
      description = "HTTPS reverse proxy of the endpoints which set `proxy.path`.";
    };

    result.deploySettings = lib.mkOption {
      internal = true;
      readOnly = true;
      type = with lib.types; attrsOf (attrsOf str);
      default =
        lib.optionalAttrs config.reverseProxy.enable {
          "reverseProxy.domain" = {
            description = ''
              Domain name of the app, with a DNS record pointing to the server.
              A Let's Encrypt certificate is ordered for it.
            '';
            example = "${app.name}.example.org";
          };
        }
        // lib.concatMapAttrs (
          componentName: component:
          lib.mapAttrs' (
            secretName: _:
            lib.nameValuePair "secrets.${componentName}.${secretName}" {
              description = ''
                Absolute path to the file with the `${secretName}` secret of the `${componentName}` service.

                > [!WARNING]
                > Application secrets are generated on the target machine on its first start.
                > For production, manage the secrets with a secrets management tool, such as `agenix` or `sops-nix`.
              '';
              example = "/run/agenix/${app.name}-${secretName}";
            }
          ) component.secrets
        ) config.components;
      description = ''
        Settings which a deployment can change, by name, each with its
        `description` and `example`. The NixOS runtime declares them as
        `forge.apps.<name>.<setting>` NixOS options.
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

    result.exposedEndpoints = lib.mkOption {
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
