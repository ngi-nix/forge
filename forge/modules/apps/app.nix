{
  config,
  forge-lib,
  lib,
  name,
  options,
  specialArgs,
  pkgs,
  ...
}:
let
  # The `parameters` before `apply`, which keeps only their values.
  declaredParameters = options.parameters.type.merge options.parameters.loc options.parameters.definitionsWithLocations;

  # Names of the parameters which can be changed at runtime.
  runtimeParameterNames = lib.attrNames (
    lib.filterAttrs (_: parameter: parameter.runtime) declaredParameters
  );
in
{
  imports = [
    ../common/assertions-warnings.nix
    ../common/recipe-metadata.nix
  ];
  config._recipeType = "apps";
  options = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = specialArgs.enable;
      defaultText = lib.literalExpression "config.forge.enable";
      description = "Whether to publish the app in Forge repository in Flake output.";
    };
    name = lib.mkOption {
      default = name;
      defaultText = lib.literalExpression ''"<name>"'';
      type = lib.types.strMatching "^(‹name›|[a-zA-Z0-9-]+)$";
      description = "Application name. Only letters, numbers and hyphens are allowed.";
      example = "my-hello";
      readOnly = true;
    };
    outputName = lib.mkOption {
      # The apps. prefix namespaces applications
      # when they're inserted into `allSystems.${system}.packages`.
      default = "apps.${config.name}";
      type = lib.types.str;
      description = "Package name to access the application, as in `nix run .#apps.my-hello`.";
      example = "apps.my-hello";
      readOnly = true;
      internal = true;
    };
    displayName = lib.mkOption {
      type = lib.types.str;
      default = config.name;
      description = "Human readable application name. Defaults to `name` if not set.";
      example = "My Hello Application";
    };
    description = lib.mkOption {
      type = lib.types.strMatching "^$|^.{1,119}\\.$";
      default = "";
      description = "Short application description. Maximum 120 characters.";
      example = "A fast and secure web server for self-hosted applications.";
    };
    longDescription = lib.mkOption {
      type = lib.types.str // {
        check = v: lib.isString v && lib.stringLength v <= 420;
        description = "string of 420 characters or fewer";
      };
      default = "";
      description = "Long application description. Maximum 420 characters.";
    };
    usage = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Application usage description in markdown format.";
      example = ''
        Launch the application in your browser at `http://localhost:8080`.

        ## Default credentials

        - Username: `admin`
        - Password: `admin`
      '';
    };
    icon = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Path to application icon in SVG format. If not specified, a default icon
        will be used.
      '';
      example = lib.literalExpression "./icon.svg";
    };
    screenshots = lib.mkOption {
      type = lib.types.listOf (
        lib.types.coercedTo lib.types.path (file: { inherit file; }) (
          lib.types.submoduleWith {
            modules = [ ./app/screenshots.nix ];
          }
        )
      );
      default = [ ];
      description = ''
        Application screenshots, shown in the application details page.

        Set this option in a `screenshots.nix` file next to the recipe.

        An item is an image file, or a set with `file` and an optional
        `caption`.
      '';
      example = lib.literalExpression ''
        [
          ./screenshots/main.png
          {
            file = ./screenshots/settings.png;
            caption = "Settings window.";
          }
        ]
      '';
    };
    links = lib.mkOption {
      type = lib.types.submoduleWith {
        specialArgs = specialArgs // {
          app = config;
        };
        modules = [ ./app/links.nix ];
      };
      default = { };
      description = "Links related to this project.";
    };
    ngi = lib.mkOption {
      type = lib.types.submoduleWith {
        specialArgs = specialArgs // {
          app = config;
        };
        modules = [ ./app/ngi.nix ];
      };
      default = { };
      description = "NGI specific options.";
    };
    categories = lib.mkOption {
      type = lib.types.listOf (lib.types.submodule ./app/categories.nix);
      default = [ specialArgs.forge-lib.categories.Uncategorised ];
      defaultText = lib.literalExpression "[ forge-lib.categories.Uncategorised ]";
      example = lib.literalExpression ''
        with forge-lib.categories; [ Office Science ];
      '';
      apply = cats: map (c: c.name) cats;
      description = ''
        A list of categories this application belongs to.

        Categories must be defined in `maintainers/categories-list.nix` file.
      '';
    };
    maintainers = lib.mkOption {
      type = lib.types.listOf lib.types.anything;
      default = [ ];
      description = ''
        A list of the maintainers of this application.

        Maintainers needs to be either a Nixpkgs maintainer or a NGI Forge
        maintainer defined in `maintainers/maintainers-list.nix` file.
      '';
      example = lib.literalExpression "with lib.maintainers; [ ngi-nix ]";
    };
    parameters = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submoduleWith {
          modules = [ ./app/parameters.nix ];
        }
      );
      default = { };
      # Recipes read the values directly, for example `app.parameters.port`.
      # Parameters with `runtime = true` are only in `runtimeParameters`, so that
      # they are substituted only when the services start.
      apply =
        parameters:
        lib.mapAttrs (_: parameter: parameter.value) (
          lib.filterAttrs (_: parameter: !parameter.runtime) parameters
        );
      description = ''
        Parameters of the application, to use in the recipe.

        In the application configuration, each parameter is its value, for
        example `config.apps.<name>.parameters.port`. Parameters with
        `runtime = true` are not here, they are in `runtimeParameters`.

        Users can change the values with the `override` function of the
        application output, for example `apps.<name>.override { port = 9090; }`.

        The value of a parameter can use the values of other parameters, for
        example `config.apps.<name>.parameters.hostname`, as long as they do
        not depend on each other.
      '';
      example = lib.literalExpression ''
        {
          port = {
            value = 8080;
            description = "Port of the web interface.";
          };
          debug = {
            value = false;
            description = "Enable debug logging.";
          };
        }
      '';
    };
    runtimeParameters = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = lib.genAttrs runtimeParameterNames (name: "\${${forge-lib.parameterEnvName name}}");
      defaultText = lib.literalExpression ''"''${FORGE_PARAMETER_<NAME>}" for each parameter with `runtime = true`'';
      readOnly = true;
      description = ''
        References to the values of the parameters with `runtime = true` at
        runtime, for example `app.runtimeParameters.dbName` is
        `"''${FORGE_PARAMETER_DB_NAME}"`. These parameters are not in
        `app.parameters`, and the other parameters are only there.

        Use them to configure the application in `process.argv` and
        `process.environment`, and in the `configData` files with
        `configData.<file>.runtimeParameters`. Scripts of the service, like
        `process.preStart`, can read the environment variables directly.

        When the service starts, each variable is the value set in the runtime,
        or the value of the parameter:

        - container: in the environment of the command, eg.
          `FORGE_PARAMETER_DB_NAME=example nix run .#apps.<name>.container`
        - NixOS: in the `/etc/forge/<name>/parameters.env` file, then restart the
          services

        Ports, endpoints, health checks and resources are configured when the
        app is built, use `app.parameters` there.
      '';
      example = lib.literalExpression ''
        {
          dbName = "''${FORGE_PARAMETER_DB_NAME}";
        }
      '';
    };
    parameterEnvironment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = lib.mapAttrs' (
        name: value: lib.nameValuePair (forge-lib.parameterEnvName name) (forge-lib.parameterToText value)
      ) (lib.getAttrs runtimeParameterNames config.parameterValues);
      defaultText = lib.literalMD "`FORGE_PARAMETER_<NAME>` and the value of each parameter with `runtime = true`";
      description = ''
        Environment variables of the parameters at runtime, with the values of
        the parameters as defaults (see `runtimeParameters`).
      '';
      readOnly = true;
      internal = true;
    };
    parameterValues = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = lib.mapAttrs (_: parameter: parameter.value) declaredParameters;
      defaultText = lib.literalMD "the `value` of each parameter";
      description = ''
        Values of all parameters, with the default values of the parameters with
        `runtime = true`, for the `override` function, the `forge` command and
        the UI. Recipes use `parameters` and `runtimeParameters`.
      '';
      readOnly = true;
      internal = true;
    };
    parameterDescriptions = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = lib.mapAttrs (_: parameter: parameter.description) declaredParameters;
      defaultText = lib.literalMD "the `description` of each parameter";
      description = "Descriptions of the parameters, for the UI.";
      readOnly = true;
      internal = true;
    };
    overriddenParameters = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
      description = "Parameters set by the `override` function of the application output.";
      internal = true;
    };
    data = lib.mkOption {
      description = ''
        Data to be re-used in an application.

        Each entry can either be a path to an existing file, or a literal
        string, which are both normalized into a `{ name, content, path }`
        attribute set.

        For strings, `path` automatically resolves to a file in the Nix store containing the string content.
      '';
      default = { };
      example = lib.literalExpression ''
        {
          configFile = ./app.conf;
          greetingMessage = "hello world";
          testFile = {
            name = "my-test-file.txt";
            path = ./test/file.txt;
          };
        }
      '';
      type =
        let
          valueType = lib.types.oneOf [
            lib.types.str
            lib.types.int
            lib.types.bool
            lib.types.float
          ];

          atomType = lib.types.oneOf [
            lib.types.path
            valueType
          ];

          toDataItem =
            value:
            if valueType.check value then
              {
                value = value;
              }
            else if lib.isPath value then
              {
                name = lib.baseNameOf value;
                path = value;
              }
            else
              # custom attribute set
              value;

          dataItemType = lib.types.coercedTo atomType toDataItem (
            lib.types.submoduleWith {
              modules = [ ./app/data.nix ];
              specialArgs = { inherit pkgs valueType; };
            }
          );
        in
        lib.types.lazyAttrsOf dataItemType;
    };

    # Portable services configuration
    # https://nixos.org/manual/nixos/unstable/#modular-services
    services = lib.mkOption {
      type = lib.types.submoduleWith {
        specialArgs = specialArgs // {
          app = config;
        };
        modules = [ ./app/services.nix ];
      };
      default = { };
      description = "Services configuration.";
    };

    # Programs configuration
    programs = lib.mkOption {
      type = lib.types.submoduleWith {
        specialArgs = specialArgs // {
          app = config;
        };
        modules = [ ./app/programs.nix ];
      };
      default = { };
      description = "Programs configuration.";
    };

    # Test configuration
    test = lib.mkOption {
      type = lib.types.submoduleWith {
        specialArgs = specialArgs // {
          app = config;
        };
        modules = [ ./app/test.nix ];
      };
      default = { };
      description = "Test configuration.";
    };

    broken = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether the app is broken.";
      # apps that use broken package should also be marked broken
      apply = self: self || lib.any forge-lib.isBroken (lib.concatLists (lib.attrValues config.packages));
    };

    unfree = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether the app is released under unfree software license.";
      # apps that use unfree package should also be marked unfree
      apply = self: self || lib.any forge-lib.isUnfree (lib.concatLists (lib.attrValues config.packages));
    };

    packages = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf lib.types.package);
      internal = true;
      readOnly = true;
      description = "Lists of packages used by application.";
    };

    result = {
      # HACK:
      # Prevent toJSON from attempting to convert the `eval` option,
      # which won't work because it's a whole NixOS evaluation.
      __toString = lib.mkOption {
        internal = true;
        readOnly = true;
        type = with lib.types; functionTo str;
        default = self: "nixos-vm-config";
      };
    };
  };

  config = {
    packages =
      let
        # Collects packages found at `attrPaths` across every item of `attrs`.
        # Each path may point at either a single package or a list of
        # packages; non-package values (e.g. `process.command` set to a
        # bare executable name) are dropped.
        collectPackages =
          attrPaths: attrs:
          lib.pipe attrs [
            (lib.mapAttrsToList (_: item: map (attrPath: lib.attrByPath attrPath [ ] item) attrPaths))
            (lib.flatten)
            (lib.filter lib.isDerivation)
          ];
      in
      {
        programs = collectPackages [
          [ "mainPackage" ]
          [ "packages" ]
        ] { programs = config.programs; };
        services = collectPackages [
          [
            "process"
            "command"
          ]
          [
            "process"
            "packages"
          ]
        ] config.services.components;
      };

    assertions =
      let
        prettyPrint = lib.generators.toPretty { multiline = false; };

        components = config.services.components;
        componentNames = lib.attrNames components;
        # Including the reverse proxy, which is not in `services.resources`.
        resourceNames =
          lib.attrNames config.services.resources ++ lib.optional reverseProxy.enable "reverse-proxy";
        # Components and resources share the same namespace (container names,
        # volumes, images and hostnames), their names must not clash.
        clashingNames = lib.intersectLists resourceNames componentNames;

        containerRuntime = config.services.runtimes.container;
        unknownContainerComponents = lib.subtractLists componentNames (
          lib.attrNames containerRuntime.components
        );
        unknownContainerResources = lib.subtractLists resourceNames (
          lib.attrNames containerRuntime.resources
        );

        programRuntime = config.programs.runtimes.program;
        mainPackage = config.programs.mainPackage;

        services = components // config.services.result.enabledResources;
        reverseProxy = config.services.reverseProxy;

        # Endpoints of the services, by `<service>.<endpoint>` name.
        allEndpoints = lib.concatMapAttrs (
          serviceName: service:
          lib.mapAttrs' (
            endpointName: endpoint: lib.nameValuePair "${serviceName}.${endpointName}" endpoint
          ) service.endpoints
        ) services;
        exposedEndpoints = lib.filterAttrs (_: endpoint: endpoint.proxy.path == null) allEndpoints;
        proxiedEndpoints = lib.filterAttrs (_: endpoint: endpoint.proxy.path != null) allEndpoints;

        # Names of the endpoints sharing the same `key`, eg. port and protocol.
        duplicates =
          key: endpoints:
          lib.concatLists (
            lib.filter (names: lib.length names > 1) (
              lib.attrValues (
                lib.groupBy' (names: name: names ++ [ name ]) [ ] (name: key endpoints.${name}) (
                  lib.attrNames endpoints
                )
              )
            )
          );

        # All services run on the same host in the NixOS runtime, unlike in
        # containers. HTTP port of the reverse proxy is not an endpoint, but it
        # is used too.
        clashingPorts = duplicates (endpoint: "${toString endpoint.port}/${endpoint.protocol}") (
          allEndpoints
          // lib.optionalAttrs reverseProxy.enable {
            "reverse-proxy.(http)" = {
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
        invalidProxiedEndpoints = lib.attrNames (
          lib.filterAttrs (
            _: endpoint:
            !(
              endpoint.protocol == "tcp"
              && lib.elem endpoint.appProtocol [
                "http"
                "https"
                "websocket"
              ]
            )
          ) proxiedEndpoints
        );

        clashingProxyPaths = duplicates (endpoint: endpoint.proxy.path) proxiedEndpoints;

        runtimeParameterHealthchecks = lib.attrNames (
          lib.filterAttrs (
            _: component: lib.any (lib.hasInfix "\${FORGE_PARAMETER_") component.healthcheck.test
          ) components
        );

        # Runtime parameters are environment variables, hence their names must
        # make valid and unique variable names (`dbName` and `db-name` would both
        # be `FORGE_PARAMETER_DB_NAME`).
        invalidRuntimeParameterNames = lib.filter (
          name: builtins.match "[a-z][A-Za-z0-9_-]*" name == null
        ) runtimeParameterNames;
        clashingRuntimeParameterNames = duplicates forge-lib.parameterEnvName (
          lib.genAttrs runtimeParameterNames lib.id
        );

        # Nginx replaces `proxy.path` with `/`, hence `/api` would make `//items`
        # from `/api/items`.
        invalidStripPrefixEndpoints = lib.attrNames (
          lib.filterAttrs (
            _: endpoint: endpoint.proxy.stripPrefix && !lib.hasSuffix "/" endpoint.proxy.path
          ) proxiedEndpoints
        );
      in
      lib.mapAttrsToList (
        componentName: component:
        let
          unknownDependsOn = lib.subtractLists componentNames component.dependsOn;
        in
        {
          condition = unknownDependsOn == [ ];
          message = ''
            App '${config.name}': services.components.${componentName}.dependsOn references unknown components: ${prettyPrint unknownDependsOn}.
            Available components: ${prettyPrint componentNames}.
          '';
        }
      ) components
      ++ [
        {
          condition = clashingNames == [ ];
          message = ''
            App '${config.name}': services.resources names clash with services.components names: ${prettyPrint clashingNames}.
            Resources and components must have unique names.
          '';
        }
        {
          condition = unknownContainerComponents == [ ];
          message = ''
            App '${config.name}': services.runtimes.container.components references unknown components: ${prettyPrint unknownContainerComponents}.
            Available components: ${prettyPrint componentNames}.
          '';
        }
        {
          condition = unknownContainerResources == [ ];
          message = ''
            App '${config.name}': services.runtimes.container.resources references unknown resources: ${prettyPrint unknownContainerResources}.
            Available resources: ${prettyPrint resourceNames}.
          '';
        }
        {
          condition = config.services.runtimes.nixos.enable -> clashingPorts == [ ];
          message = ''
            App '${config.name}': services endpoints use the same port: ${prettyPrint clashingPorts}.
            Endpoints must have unique ports, because services run on the same host in the NixOS runtime.
          '';
        }
        {
          condition = clashingForwardedPorts == [ ];
          message = ''
            App '${config.name}': services endpoints use the same forwarded port: ${prettyPrint clashingForwardedPorts}.
            Set unique `forwardedPort` of these endpoints.
          '';
        }
        {
          condition = invalidProxiedEndpoints == [ ];
          message = ''
            App '${config.name}': services endpoints with `proxy.path` can't be proxied: ${prettyPrint invalidProxiedEndpoints}.
            Proxied endpoints must be TCP endpoints with `http`, `https` or `websocket` application protocol.
          '';
        }
        {
          condition = clashingProxyPaths == [ ];
          message = ''
            App '${config.name}': services endpoints use the same `proxy.path`: ${prettyPrint clashingProxyPaths}.
          '';
        }
        {
          condition = invalidStripPrefixEndpoints == [ ];
          message = ''
            App '${config.name}': services endpoints with `proxy.stripPrefix` must have `proxy.path` ending with `/`: ${prettyPrint invalidStripPrefixEndpoints}.
          '';
        }
        {
          # The health checks are not run by a shell, references are not expanded.
          condition = runtimeParameterHealthchecks == [ ];
          message = ''
            App '${config.name}': services.components.<name>.healthcheck.test can't use `runtimeParameters`, use `parameters` instead: ${prettyPrint runtimeParameterHealthchecks}.
          '';
        }
        {
          condition = invalidRuntimeParameterNames == [ ];
          message = ''
            App '${config.name}': names of parameters with `runtime = true` must start with a lowercase letter and contain only letters, digits, `_` and `-`: ${prettyPrint invalidRuntimeParameterNames}.
          '';
        }
        {
          condition = clashingRuntimeParameterNames == [ ];
          message = ''
            App '${config.name}': parameters with `runtime = true` have the same environment variable name: ${prettyPrint clashingRuntimeParameterNames}.
          '';
        }
        {
          condition = !(config.services.resources ? reverse-proxy);
          message = ''
            App '${config.name}': services.resources.reverse-proxy is reserved for the HTTPS reverse proxy.
            Set `proxy.path` of the endpoints to serve them by the reverse proxy, or rename the resource.
          '';
        }
        {
          condition = programRuntime.enable -> mainPackage != null;
          message = ''
            App '${config.name}': programs.runtimes.program.enable requires programs.mainPackage to be set.
          '';
        }
        {
          condition =
            (programRuntime.enable && mainPackage != null)
            -> lib.hasAttrByPath [ "meta" "mainProgram" ] mainPackage;
          message = ''
            App '${config.name}': programs.mainPackage is missing the meta.mainProgram attribute.
          '';
        }
      ];
  };
}
