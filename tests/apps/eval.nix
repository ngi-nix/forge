# Evaluation tests of app configuration: assertions, option types, computed
# values, warnings, NixOS module, flake outputs, parameters and unfree apps.
# No app is built.
#
# All apps are evaluated in one Forge instance. `good`, `program` and
# `services-warning` are valid. Each wrong app is `base` with one thing
# changed, and is named after what is wrong with it. Unfree apps are evaluated
# in other instances, which import Nixpkgs with unfree packages allowed or not.
{
  lib,
  pkgs,
  testLib,
}:
let
  # Valid app, base of all other apps.
  base = {
    parameters.port = {
      value = 5000;
      description = "Port of web interface.";
    };
    services = {
      components.web = {
        process.command = pkgs.hello;
        secrets.key = {
          value = "default-key";
          description = "Key.";
        };
        # Fractional duration is accepted.
        healthcheck.interval = "1.5m";
        endpoints.http = {
          port = 5000;
          proxy.path = "/";
        };
        # Exposed endpoint, not proxied.
        endpoints.metrics.port = 9100;
      };
      resources.db.endpoints.sql = {
        port = 5432;
        appProtocol = "postgresql";
      };
      # Disabled resource, left out of enabled resources.
      resources.off.enable = false;
      runtimes.container.enable = true;
      runtimes.nixos.enable = true;
    };
  };

  web = config: { services.components.web = config; };

  # Wrong apps which must fail exactly one assertion, identified by its id.
  failingAssertions = {
    unknown-depends-on = {
      config = web { dependsOn = [ "nope" ]; };
      id = "services.components.web.dependsOn.unknown";
    };
    clashing-names = {
      config.services.resources.web = { };
      id = "services.resources.name.clashing";
    };
    invalid-resource-name = {
      config.services.resources.my_db = { };
      id = "services.resources.name.invalid";
    };
    resource-name-with-leading-digit = {
      config.services.resources."1db" = { };
      id = "services.resources.name.invalid";
    };
    unknown-container-component = {
      config.services.runtimes.container.components.nope = { };
      id = "services.runtimes.container.components.unknown";
    };
    unknown-container-resource = {
      config.services.runtimes.container.resources.nope = { };
      id = "services.runtimes.container.resources.unknown";
    };
    clashing-ports = {
      config.services.components.other = {
        process.command = pkgs.hello;
        endpoints.http = {
          port = 9100;
          forwardedPort = 9101;
        };
      };
      id = "services.endpoints.port.clashing";
    };
    clashing-forwarded-ports = {
      config = web {
        endpoints.other = {
          port = 9200;
          forwardedPort = 9100;
        };
      };
      id = "services.endpoints.forwardedPort.clashing";
    };
    proxied-udp = {
      config = web {
        endpoints.dns = {
          port = 5353;
          protocol = "udp";
          proxy.path = "/dns";
        };
      };
      id = "services.endpoints.proxy.unsupported";
    };
    clashing-proxy-paths = {
      config = web {
        endpoints.other = {
          port = 9200;
          proxy.path = "/";
        };
      };
      id = "services.endpoints.proxy.path.clashing";
    };
    strip-prefix-without-slash = {
      config = web {
        endpoints.api = {
          port = 9200;
          proxy.path = "/api";
          proxy.stripPrefix = true;
        };
      };
      id = "services.endpoints.proxy.stripPrefix.invalid";
    };
    reserved-reverse-proxy = {
      config.services.resources.reverse-proxy = { };
      id = "services.resources.reverse-proxy.reserved";
    };
    program-without-main-package = {
      config.programs.runtimes.program.enable = true;
      id = "programs.runtimes.program.without-mainPackage";
    };
    main-package-without-main-program = {
      config.programs = {
        runtimes.program.enable = true;
        mainPackage = pkgs.emptyFile;
      };
      id = "programs.mainPackage.without-mainProgram";
    };
  };

  # Wrong apps which must fail on the type of an option.
  #
  # A case is the `option` name and its wrong `value`, or, for names of
  # attributes, its `config` and `read` which returns the checked value. An
  # option name which does not exist stops the check, instead of passing the
  # test.
  failingTypes = {
    bad-duration = {
      option = "services.components.web.healthcheck.interval";
      value = "3 sec";
    };
    bad-duration-separator = {
      option = "services.components.web.healthcheck.interval";
      value = "1x5s";
    };
    zero-retries = {
      option = "services.components.web.healthcheck.retries";
      value = 0;
    };
    zero-vm-cores = {
      option = "services.runtimes.nixos.vm.cores";
      value = 0;
    };
    multi-line-secret = {
      option = "services.components.web.secrets.key.value";
      value = "a\nb";
    };
    secret-name-with-dot = {
      config = web {
        secrets."api.key" = {
          value = "default-key";
          description = "Key.";
        };
      };
      read = app: lib.mapAttrsToList (_: secret: secret.name) app.services.components.web.secrets;
    };
    secret-name-with-leading-digit = {
      config = web {
        secrets."2fa-key" = {
          value = "default-key";
          description = "Key.";
        };
      };
      read = app: lib.mapAttrsToList (_: secret: secret.name) app.services.components.web.secrets;
    };
    component-name-with-leading-digit = {
      config.services.components."0web".process.command = pkgs.hello;
      read = app: lib.mapAttrsToList (_: component: component.name) app.services.components;
    };
    maintainer-without-name = {
      option = "maintainers";
      value = [ { github = "nobody"; } ];
    };
    proxy-path-without-slash = {
      option = "services.components.web.endpoints.http.proxy.path";
      value = "no-slash";
    };
  };

  typeCases = lib.mapAttrs (
    _: case:
    if case ? option then
      let
        path = lib.splitString "." case.option;
      in
      {
        config = lib.setAttrByPath path case.value;
        read = lib.getAttrFromPath path;
      }
    else
      case
  ) failingTypes;

  forge = testLib.evalForge {
    apps = {
      good = base;
      # Without services runtimes, with a program.
      program = {
        programs = {
          mainPackage = pkgs.hello;
          runtimes.program.enable = true;
        };
        test.programs.script = "hello";
      };
      services-warning = lib.mkMerge [
        base
        {
          services.warnings = [
            {
              condition = true;
              message = "services warning";
            }
          ];
        }
      ];
    }
    // lib.mapAttrs (
      _: case:
      lib.mkMerge [
        base
        case.config
      ]
    ) (failingAssertions // typeCases);
  };

  apps = forge.config.forge.apps;
  package = name: forge.packages."apps.${name}";

  failedIds = app: map (a: a.id) (lib.filter (a: !a.condition) app.assertions);

  # `id` if it is the id of the only failed assertion of `app`, otherwise all
  # failed ids, to show them in the test failure.
  onlyFailure =
    id: app:
    let
      ids = failedIds app;
    in
    if ids == [ id ] then id else ids;

  fails = value: !(builtins.tryEval (lib.deepSeq value value)).success;

  # Which outputs of runtimes an app package has.
  hasOutputs =
    package:
    lib.genAttrs [ "container" "services" "vm" "nixosModules" "program" ] (output: package ? ${output});

  # NixOS configuration with the NixOS module of `good` app, in trial or
  # deployment mode.
  nixos =
    trial:
    pkgs.nixos {
      imports = [ (package "good").nixosModules.${if trial then "trial" else "default"} ];
      system.stateVersion = lib.trivial.release;
    };

  hasDefaultSecretsWarning =
    trial: lib.any (lib.hasInfix "insecure default secrets") (nixos trial).config.warnings;

  # NixOS options of `good` app, as shown in UI.
  uiDeployOptions =
    (testLib.toUiConfig forge.config.forge).apps.good.services.runtimes.nixos.deployOptions;
  nixosOptionNames = map (option: option.name) (
    lib.optionAttrSetToDocList (nixos false).options.forge.apps.good
  );

  # NixOS options of `good` app which a deployment can set, i.e. not internal.
  # `visible` is not always a bool.
  nixosDeployableOptionNames = map (option: option.name) (
    lib.filter (option: option.visible != false && !option.internal) (
      lib.optionAttrSetToDocList (nixos false).options.forge.apps.good
    )
  );

  # Forge which imports Nixpkgs itself, with unfree packages allowed or not.
  # `unfree-forge` is marked unfree in Forge, `unfree-nixpkgs` runs an unfree
  # package of Nixpkgs, `free` is not unfree.
  unfreeForge =
    allowUnfree:
    testLib.evalForgeWithNixpkgs (
      { pkgs, ... }:
      {
        inherit allowUnfree;
        apps = {
          free = base;
          unfree-forge = lib.mkMerge [
            base
            { unfree = true; }
          ];
          unfree-nixpkgs = lib.mkMerge [
            base
            (web { process.command = lib.mkForce pkgs.unrar; })
          ];
        };
      }
    );

  denied = unfreeForge false;
  allowed = unfreeForge true;

  # Derivations of runtime outputs of an app.
  runtimeDrvPaths = app: lib.mapAttrs (_: output: output.drvPath) { inherit (app) container vm; };

  # Whether unfree apps of flake `outputs` evaluate, with their NixOS module in
  # a NixOS system, and are not replaced by unfree warning.
  unfreeEvaluates =
    outputs:
    lib.genAttrs [ "forge" "nixpkgs" ] (
      kind:
      let
        name = "unfree-${kind}";
        app = outputs."apps.${name}";
        system = pkgs.nixos {
          imports = [ app.nixosModules.trial ];
          system.stateVersion = lib.trivial.release;
          # Minimal bootable system.
          fileSystems."/" = {
            device = "/dev/sda1";
            fsType = "ext4";
          };
          boot.loader.grub.enable = false;
        };
      in
      app.name != "empty-file" && !fails system.config.system.build.toplevel.drvPath
    );

  inherit (apps.good) services;
  endpointNames = map (e: "${e.serviceName}.${e.endpointName}");
  ports = lib.mapAttrs (_: map (endpoint: endpoint.port));
in
testLib.mkEvalCheck "forge-tests-apps-eval" (
  lib.runTests (
    # Assertions
    {
      testGoodAppHasNoFailedAssertions = {
        expr = failedIds apps.good;
        expected = [ ];
      };
      testWrongAppFailsToEvaluate = {
        expr = fails (package "unknown-depends-on").drvPath;
        expected = true;
      };
    }
    // lib.mapAttrs' (
      name: case:
      lib.nameValuePair "testAssertion-${name}" {
        expr = onlyFailure case.id apps.${name};
        expected = case.id;
      }
    ) failingAssertions

    # Option types
    // lib.mapAttrs' (
      name: case:
      lib.nameValuePair "testType-${name}" {
        expr = {
          wrong = fails (case.read apps.${name});
          good = fails (case.read apps.good);
        };
        expected = {
          wrong = true;
          good = false;
        };
      }
    ) typeCases

    # Computed values
    // {
      testReverseProxyEnabledByProxyPath = {
        expr = {
          good = services.reverseProxy.enable;
          program = apps.program.services.reverseProxy.enable;
        };
        expected = {
          good = true;
          program = false;
        };
      };
      testProxiedEndpoints = {
        expr = endpointNames services.derived.proxiedEndpoints;
        expected = [ "web.http" ];
      };
      testEnabledResources = {
        expr = lib.attrNames services.derived.enabledResources;
        expected = [
          "db"
          "reverse-proxy"
        ];
      };
      testExposedEndpoints = {
        expr = ports services.derived.exposedEndpoints;
        expected = {
          db = [ 5432 ];
          reverse-proxy = [ 443 ];
          web = [ 9100 ];
        };
      };
      testForwardedPorts = {
        expr = {
          reverse-proxy = services.reverseProxy.endpoint.forwardedPort;
          metrics = services.components.web.endpoints.metrics.forwardedPort;
        };
        expected = {
          reverse-proxy = 10443;
          metrics = 9100;
        };
      };
    }

    # Warnings
    // {
      testServicesWarningIsAppWarning = {
        expr = lib.elem "services warning" (map (w: w.message) apps.services-warning.warnings);
        expected = true;
      };
      testDefaultSecretsWarningOnlyInTrial = {
        expr = {
          trial = hasDefaultSecretsWarning true;
          deployment = hasDefaultSecretsWarning false;
        };
        expected = {
          trial = true;
          deployment = false;
        };
      };
    }

    # NixOS module
    // {
      testUiDeployOptionsAreNixosOptions = {
        expr = lib.partition (name: lib.elem name nixosOptionNames) (
          map (option: option.name) uiDeployOptions
        );
        expected = {
          right = [
            "forge.apps.good.reverseProxy.domain"
            "forge.apps.good.secrets.web.key"
          ];
          wrong = [ ];
        };
      };
      testNixosDeployOptionsAreUiDeployOptions = {
        expr = lib.subtractLists (map (option: option.name) uiDeployOptions) nixosDeployableOptionNames;
        expected = [ ];
      };
    }

    # Flake outputs
    // {
      testOutputsOfServices = {
        expr = hasOutputs (package "good");
        expected = {
          container = true;
          services = true;
          vm = true;
          nixosModules = true;
          program = false;
        };
      };
      testOutputsOfProgram = {
        expr = hasOutputs (package "program");
        expected = {
          container = false;
          services = false;
          vm = false;
          nixosModules = false;
          program = true;
        };
      };
      # SBOM of apps with services and with a program. Like the package SBOM,
      # it is not a flake output, so it is not built by checks.
      testOutputsHaveSbom = {
        expr = lib.genAttrs [ "good" "program" ] (name: {
          inherit ((package name).sbom) name;
          isOutput = forge.packages ? "apps.${name}.sbom";
        });
        expected = {
          good = {
            name = "good.cdx.json";
            isOutput = false;
          };
          program = {
            name = "program.cdx.json";
            isOutput = false;
          };
        };
      };
      testHasTests = {
        expr = {
          good = (package "good").forge.hasTests;
          program = (package "program").forge.hasTests;
        };
        expected = {
          good = false;
          program = true;
        };
      };
    }

    # Parameters
    // {
      testOverride = {
        expr = ((package "good").override { port = 9090; }).config.parameters.port;
        expected = 9090;
      };
      testOverrideKeepsEarlierOverrides = {
        expr = (((package "good").override { port = 9090; }).override { }).config.parameters.port;
        expected = 9090;
      };
      testOverrideUnknownParameter = {
        expr = fails ((package "good").override { nope = 1; }).drvPath;
        expected = true;
      };
      testOverrideWrongType = {
        expr = fails ((package "good").override { port = "9090"; }).drvPath;
        expected = true;
      };
    }

    # Unfree apps
    // {
      testUnfreeWithoutAllowUnfree = {
        expr = unfreeEvaluates denied.packages;
        expected = {
          forge = false;
          nixpkgs = false;
        };
      };
      testUnfreeWithAllowUnfree = {
        expr = unfreeEvaluates allowed.packages;
        expected = {
          forge = true;
          nixpkgs = true;
        };
      };
      testUnfreeIsReplacedByWarning = {
        expr = lib.mapAttrs (_: output: output.name) {
          inherit (denied.packages."apps.unfree-forge") container vm;
        };
        expected = {
          container = "empty-file";
          vm = "empty-file";
        };
      };
      testUnfreeOutputs = {
        expr = unfreeEvaluates denied.unfree;
        expected = {
          forge = true;
          nixpkgs = true;
        };
      };
      testUnfreeOutputsWithAllowUnfree = {
        expr = lib.genAttrs [ "unfree-forge" "unfree-nixpkgs" ] (
          name: runtimeDrvPaths allowed.unfree."apps.${name}"
        );
        expected = lib.genAttrs [ "unfree-forge" "unfree-nixpkgs" ] (
          name: runtimeDrvPaths allowed.packages."apps.${name}"
        );
      };
      testFreeUnfreeOutputsAreSame = {
        expr = runtimeDrvPaths denied.unfree."apps.free";
        expected = runtimeDrvPaths denied.packages."apps.free";
      };
      testUnfreeOutputsHaveParameters = {
        expr = (denied.unfree."apps.unfree-forge".override { port = 9090; }).config.parameters.port;
        expected = 9090;
      };
    }
  )
)
