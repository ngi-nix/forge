{
  config,
  specialArgs,
  lib,

  app,
  ...
}:
let
  enabledUserResources = lib.filterAttrs (_: resource: resource.enable) config.resources;

  # All endpoints of given services, as `{ serviceName, endpointName, endpoint }`.
  endpointsOf =
    services:
    lib.concatLists (
      lib.mapAttrsToList (
        serviceName: service:
        lib.mapAttrsToList (endpointName: endpoint: {
          inherit serviceName endpointName endpoint;
        }) service.endpoints
      ) services
    );

  # Endpoints with `proxy.path` are served by the reverse proxy.
  isProxied = e: e.endpoint.proxy.path != null;
in
{
  imports = [ ../../common/assertions-warnings.nix ];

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

    # Values derived from the configuration above, read by runtimes and UI.
    # Not to be confused with what runtimes build (`runtimes/*/results.nix`).
    derived.enabledResources = lib.mkOption {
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

    derived.proxiedEndpoints = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.raw;
      default = lib.filter isProxied (endpointsOf (config.components // enabledUserResources));
      description = ''
        Endpoints proxied by the reverse proxy, as
        `{ serviceName, endpointName, endpoint }`.
      '';
    };

    derived.exposedEndpoints = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.raw;
      default = lib.mapAttrs (
        _: service:
        lib.sortOn (endpoint: endpoint.port) (
          lib.filter (endpoint: endpoint.proxy.path == null) (lib.attrValues service.endpoints)
        )
      ) (config.components // config.derived.enabledResources);
      description = ''
        Endpoints exposed by the service components and enabled resources, by name,
        sorted by port. Endpoints proxied by the reverse proxy are internal, hence
        not included.
      '';
    };
  };

  config.assertions =
    let
      prettyPrint = lib.generators.toPretty { multiline = false; };

      componentNames = lib.attrNames config.components;
      # Including the reverse proxy, which is not in `resources`.
      resourceNames =
        lib.attrNames config.resources ++ lib.optional config.reverseProxy.enable "reverse-proxy";
      # Components and resources share the same namespace (container names,
      # volumes, images and hostnames), their names must not clash.
      clashingNames = lib.intersectLists resourceNames componentNames;

      # Resource names are used in names of containers, volumes and as host
      # names, like component names.
      invalidResourceNames = lib.filter (name: lib.match "[a-zA-Z][a-zA-Z0-9-]*" name == null) (
        lib.attrNames config.resources
      );

      containerRuntime = config.runtimes.container;
      unknownContainerComponents = lib.subtractLists componentNames (
        lib.attrNames containerRuntime.components
      );
      unknownContainerResources = lib.subtractLists resourceNames (
        lib.attrNames containerRuntime.resources
      );

      allEndpoints = endpointsOf (config.components // config.derived.enabledResources);
      exposedEndpoints = lib.filter (e: !isProxied e) allEndpoints;
      inherit (config.derived) proxiedEndpoints;

      endpointName = e: "${e.serviceName}.${e.endpointName}";
      endpointNames = map endpointName;

      # Names of the endpoints sharing the same `key`, eg. port and protocol.
      duplicates =
        key: endpoints:
        endpointNames (
          lib.concatLists (
            lib.filter (group: lib.length group > 1) (
              lib.attrValues (lib.groupBy (e: key e.endpoint) endpoints)
            )
          )
        );

      # All services run on the same host in the NixOS runtime, unlike in
      # containers. HTTP port of the reverse proxy is not an endpoint, but it
      # is used too.
      clashingPorts = duplicates (endpoint: "${toString endpoint.port}/${endpoint.protocol}") (
        allEndpoints
        ++ lib.optional config.reverseProxy.enable {
          serviceName = "reverse-proxy";
          endpointName = "(http)";
          endpoint = {
            port = 80;
            protocol = "tcp";
          };
        }
      );

      # Exposed endpoints are forwarded to the same host by the container
      # and NixOS VM runtimes.
      clashingForwardedPorts = duplicates (
        endpoint: "${toString endpoint.forwardedPort}/${endpoint.protocol}"
      ) exposedEndpoints;

      # Proxied endpoints must use a protocol which can be proxied.
      invalidProxiedEndpoints = endpointNames (
        lib.filter (
          e:
          !(
            e.endpoint.protocol == "tcp"
            && lib.elem e.endpoint.appProtocol [
              "http"
              "https"
              "websocket"
            ]
          )
        ) proxiedEndpoints
      );

      clashingProxyPaths = duplicates (endpoint: endpoint.proxy.path) proxiedEndpoints;

      # Nginx replaces `proxy.path` with `/`, hence `/api` would make `//items`
      # from `/api/items`.
      invalidStripPrefixEndpoints = endpointNames (
        lib.filter (
          e: e.endpoint.proxy.stripPrefix && !lib.hasSuffix "/" e.endpoint.proxy.path
        ) proxiedEndpoints
      );
    in
    lib.mapAttrsToList (
      componentName: component:
      let
        unknownDependsOn = lib.subtractLists componentNames component.dependsOn;
      in
      {
        id = "services.components.${componentName}.dependsOn.unknown";
        condition = unknownDependsOn == [ ];
        message = ''
          App '${app.name}': services.components.${componentName}.dependsOn references unknown components: ${prettyPrint unknownDependsOn}.
          Available components: ${prettyPrint componentNames}.
        '';
      }
    ) config.components
    ++ [
      {
        id = "services.resources.name.invalid";
        condition = invalidResourceNames == [ ];
        message = ''
          App '${app.name}': services.resources have invalid names: ${prettyPrint invalidResourceNames}.
          Only letters, numbers and hyphens are allowed, and names must start with a letter.
        '';
      }
      {
        id = "services.resources.name.clashing";
        condition = clashingNames == [ ];
        message = ''
          App '${app.name}': services.resources names clash with services.components names: ${prettyPrint clashingNames}.
          Resources and components must have unique names.
        '';
      }
      {
        id = "services.runtimes.container.components.unknown";
        condition = unknownContainerComponents == [ ];
        message = ''
          App '${app.name}': services.runtimes.container.components references unknown components: ${prettyPrint unknownContainerComponents}.
          Available components: ${prettyPrint componentNames}.
        '';
      }
      {
        id = "services.runtimes.container.resources.unknown";
        condition = unknownContainerResources == [ ];
        message = ''
          App '${app.name}': services.runtimes.container.resources references unknown resources: ${prettyPrint unknownContainerResources}.
          Available resources: ${prettyPrint resourceNames}.
        '';
      }
      {
        id = "services.endpoints.port.clashing";
        condition = config.runtimes.nixos.enable -> clashingPorts == [ ];
        message = ''
          App '${app.name}': services endpoints use the same port: ${prettyPrint clashingPorts}.
          Endpoints must have unique ports, because services run on the same host in the NixOS runtime.
        '';
      }
      {
        id = "services.endpoints.forwardedPort.clashing";
        condition = clashingForwardedPorts == [ ];
        message = ''
          App '${app.name}': services endpoints use the same forwarded port: ${prettyPrint clashingForwardedPorts}.
          Set unique `forwardedPort` of these endpoints.
        '';
      }
      {
        id = "services.endpoints.proxy.unsupported";
        condition = invalidProxiedEndpoints == [ ];
        message = ''
          App '${app.name}': services endpoints with `proxy.path` can't be proxied: ${prettyPrint invalidProxiedEndpoints}.
          Proxied endpoints must be TCP endpoints with `http`, `https` or `websocket` application protocol.
        '';
      }
      {
        id = "services.endpoints.proxy.path.clashing";
        condition = clashingProxyPaths == [ ];
        message = ''
          App '${app.name}': services endpoints use the same `proxy.path`: ${prettyPrint clashingProxyPaths}.
        '';
      }
      {
        id = "services.endpoints.proxy.stripPrefix.invalid";
        condition = invalidStripPrefixEndpoints == [ ];
        message = ''
          App '${app.name}': services endpoints with `proxy.stripPrefix` must have `proxy.path` ending with `/`: ${prettyPrint invalidStripPrefixEndpoints}.
        '';
      }
      {
        id = "services.resources.reverse-proxy.reserved";
        condition = !(config.resources ? reverse-proxy);
        message = ''
          App '${app.name}': services.resources.reverse-proxy is reserved for the HTTPS reverse proxy.
          Set `proxy.path` of the endpoints to serve them by the reverse proxy, or rename the resource.
        '';
      }
    ];
}
