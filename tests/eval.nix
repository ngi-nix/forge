# Evaluation tests of app configuration: assertions, option types, computed
# values and flake outputs. No app is built.
#
# Each entry of `apps` is a small app. Apps with wrong configuration are named
# after what is wrong with them.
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
        endpoints.http = {
          port = 5000;
          proxy.path = "/";
        };
        endpoints.metrics.port = 9100;
      };
      resources.db.endpoints.sql = {
        port = 5432;
        appProtocol = "postgresql";
      };
      resources.off.enable = false;
      runtimes.container.enable = true;
      runtimes.nixos.enable = true;
    };
  };

  web = config: { services.components.web = config; };

  # Wrong apps which must fail an assertion, with a part of its message.
  failingAssertions = {
    unknown-depends-on = {
      config = web { dependsOn = [ "nope" ]; };
      message = "dependsOn references unknown components";
    };
    clashing-names = {
      config.services.resources.web = { };
      message = "names clash with services.components names";
    };
    invalid-resource-name = {
      config.services.resources.my_db = { };
      message = "services.resources have invalid names";
    };
    unknown-container-component = {
      config.services.runtimes.container.components.nope = { };
      message = "container.components references unknown components";
    };
    unknown-container-resource = {
      config.services.runtimes.container.resources.nope = { };
      message = "container.resources references unknown resources";
    };
    clashing-ports = {
      config.services.components.other = {
        process.command = pkgs.hello;
        endpoints.http.port = 9100;
      };
      message = "services endpoints use the same port";
    };
    clashing-forwarded-ports = {
      config = web {
        endpoints.other = {
          port = 9200;
          forwardedPort = 9100;
        };
      };
      message = "services endpoints use the same forwarded port";
    };
    proxied-udp = {
      config = web {
        endpoints.dns = {
          port = 5353;
          protocol = "udp";
          proxy.path = "/dns";
        };
      };
      message = "can't be proxied";
    };
    clashing-proxy-paths = {
      config = web {
        endpoints.other = {
          port = 9200;
          proxy.path = "/";
        };
      };
      message = "services endpoints use the same `proxy.path`";
    };
    strip-prefix-without-slash = {
      config = web {
        endpoints.api = {
          port = 9200;
          proxy.path = "/api";
          proxy.stripPrefix = true;
        };
      };
      message = "must have `proxy.path` ending with `/`";
    };
    reserved-reverse-proxy = {
      config.services.resources.reverse-proxy = { };
      message = "reverse-proxy is reserved";
    };
    program-without-main-package = {
      config.programs.runtimes.program.enable = true;
      message = "requires programs.mainPackage to be set";
    };
    main-package-without-main-program = {
      config.programs = {
        runtimes.program.enable = true;
        mainPackage = pkgs.emptyFile;
      };
      message = "is missing the meta.mainProgram attribute";
    };
  };

  # Wrong apps which must fail on the type of an option. `read` returns the
  # value of that option.
  failingTypes = {
    bad-duration = {
      config = web { healthcheck.interval = "3 sec"; };
      read = app: app.services.components.web.healthcheck.interval;
    };
    zero-retries = {
      config = web { healthcheck.retries = 0; };
      read = app: app.services.components.web.healthcheck.retries;
    };
    zero-vm-cores = {
      config.services.runtimes.nixos.vm.cores = 0;
      read = app: app.services.runtimes.nixos.vm.cores;
    };
    multi-line-secret = {
      config = web { secrets.key.value = "a\nb"; };
      read = app: app.services.components.web.secrets.key.value;
    };
    maintainer-without-name = {
      config.maintainers = [ { github = "nobody"; } ];
      read = app: app.maintainers;
    };
    proxy-path-without-slash = {
      config = web { endpoints.http.proxy.path = "no-slash"; };
      read = app: app.services.components.web.endpoints.http.proxy.path;
    };
  };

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
    }
    // lib.mapAttrs (
      _: case:
      lib.mkMerge [
        base
        case.config
      ]
    ) (failingAssertions // failingTypes);
  };

  apps = forge.config.forge.apps;
  package = name: forge.packages."apps.${name}";

  failedMessages = app: map (a: a.message) (lib.filter (a: !a.condition) app.assertions);
  fails = value: !(builtins.tryEval (lib.deepSeq value value)).success;

  inherit (apps.good) services;
  endpointNames = map (e: "${e.serviceName}.${e.endpointName}");
  ports = lib.mapAttrs (_: map (endpoint: endpoint.port));
in
testLib.mkEvalCheck "forge-tests-eval" (
  lib.runTests (
    # Assertions
    {
      testGoodAppHasNoFailedAssertions = {
        expr = failedMessages apps.good;
        expected = [ ];
      };
      testWrongAppFailsToBuild = {
        expr = fails (package "unknown-depends-on").drvPath;
        expected = true;
      };
    }
    // lib.mapAttrs' (
      name: case:
      lib.nameValuePair "testAssertion-${name}" {
        expr = lib.any (lib.hasInfix case.message) (failedMessages apps.${name});
        expected = true;
      }
    ) failingAssertions

    # Option types
    // lib.mapAttrs' (
      name: case:
      lib.nameValuePair "testType-${name}" {
        expr = fails (case.read apps.${name});
        expected = true;
      }
    ) failingTypes

    # Computed values
    // {
      testReverseProxyEnabledByProxyPath = {
        expr = [
          services.reverseProxy.enable
          apps.program.services.reverseProxy.enable
        ];
        expected = [
          true
          false
        ];
      };
      testProxiedEndpoints = {
        expr = endpointNames services.result.proxiedEndpoints;
        expected = [ "web.http" ];
      };
      testEnabledResources = {
        expr = lib.attrNames services.result.enabledResources;
        expected = [
          "db"
          "reverse-proxy"
        ];
      };
      testExposedEndpoints = {
        expr = ports services.result.exposedEndpoints;
        expected = {
          db = [ 5432 ];
          reverse-proxy = [ 443 ];
          web = [ 9100 ];
        };
      };
      testForwardedPorts = {
        expr = [
          services.reverseProxy.endpoint.forwardedPort
          services.components.web.endpoints.metrics.forwardedPort
        ];
        expected = [
          10443
          9100
        ];
      };
      testDeploySettings = {
        expr = lib.attrNames services.result.deploySettings;
        expected = [
          "reverseProxy.domain"
          "secrets.web.key"
        ];
      };
    }

    # Flake outputs
    // {
      testOutputsOfServices = {
        expr = lib.intersectLists [ "container" "services" "vm" "nixosModules" "program" ] (
          lib.attrNames (package "good")
        );
        expected = [
          "container"
          "nixosModules"
          "services"
          "vm"
        ];
      };
      testOutputsOfProgram = {
        expr = lib.intersectLists [ "container" "services" "vm" "nixosModules" "program" ] (
          lib.attrNames (package "program")
        );
        expected = [ "program" ];
      };
      testHasTests = {
        expr = [
          (package "good").forge.hasTests
          (package "program").forge.hasTests
        ];
        expected = [
          false
          true
        ];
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
  )
)
