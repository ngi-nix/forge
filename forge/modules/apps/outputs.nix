# Flake outputs of apps: `packages."apps.<name>"` and its attributes
# (`container`, `vm`, `test`, ...), built from `config.forge.apps`.
{
  config,
  lib,
  bombon,
  forge-inputs,
  forge-lib,
  pkgs,
  system,
  ...
}:
{
  config =
    let
      buildApp = import ./build.nix {
        inherit
          lib
          pkgs
          bombon
          forge-inputs
          forge-lib
          system
          ;
        forgeConfig = config;
      };

      # The app package is the shell bundle, with the other outputs in passthru.
      shellBundle =
        app:
        let
          build = buildApp app;
        in
        build.programs.shell.overrideAttrs (_: {
          passthru = mkPassthru app build;
        });

      mkPassthru =
        app: build:
        let
          inherit (app) test;
          inherit (app.services) runtimes;

          isRunnable = t: t.script != "" && !t.broken;

          hasServicesTest = isRunnable test.services;
          hasProgramsTest = isRunnable test.programs;

          tests = lib.mergeAttrsList [
            (lib.optionalAttrs (hasServicesTest && runtimes.container.enable) {
              test-services-container = build.tests.container;
            })
            (lib.optionalAttrs (hasServicesTest && runtimes.nixos.enable) {
              test-services-nixos = build.tests.nixos;
            })
            (lib.optionalAttrs hasProgramsTest {
              test-programs = build.tests.programs;
            })
          ];
        in
        {
          config = app;
          forge.recipeType = app.recipeType;
          forge.broken = app.broken;
          forge.unfree = app.unfree;
          forge.hasTests = tests != { };
          packages = app.packages;
          sbom = build.sbom;
          # Return a new version of the app with parameters overwritten.
          #
          # For example, if `apps.<name>` declares `port = 8080;`, we can:
          # `apps.<name>.override { port = 9090; }`
          override =
            newParameters:
            let
              oldParameters = app.parameters;

              # Assert that new parameters are declared by the app, with the same types.
              checkedParameters = forge-lib.checkParameters {
                appName = app.name;
                declaredParameters = oldParameters;
                parameters = newParameters;
              };

              # Keep the parameters set by earlier `override` calls,
              # because `appWithParameters` starts again from the recipe.
              # Keep only these, not all values, so that the value of a
              # parameter can use the values of other parameters.
              allParameters = app.overriddenParameters // checkedParameters;

              newApp = bundle (config.forge.appWithParameters app.name allParameters);
            in
            # Evaluate and check all parameters, so we catch all invalid ones,
            # even if no app output reads them. Then, return the overwritten app.
            lib.seq checkedParameters newApp;
        }
        // lib.optionalAttrs app.programs.runtimes.program.enable {
          program = build.programs.program;
        }
        // lib.optionalAttrs app.services.runtimes.container.enable {
          container = build.container.trial.runContainer;
          services = build.container.trial.sandboxRunners;
        }
        // lib.optionalAttrs app.services.runtimes.nixos.enable {
          vm = build.nixos.trial.vm;
          nixosModules.default = build.nixos.deployment.nixosModule;
          # Module of the VM and tests, for trying the app with insecure defaults.
          nixosModules.trial = build.nixos.trial.module;
        }
        // tests
        // {
          test = pkgs.linkFarm "${app.name}-tests" (
            lib.mapAttrsToList (name: path: {
              name = lib.removePrefix "test-" name;
              inherit path;
            }) tests
          );
        };

      enabledApps = lib.filterAttrs (_: app: !app.broken && app.enable) config.forge.apps;

      handleUnfree = forge-lib.handleUnfree pkgs;

      # App warnings and assertions are checked only when the app is evaluated,
      # to not slow down evaluation of other flake outputs.
      bundle =
        app:
        forge-lib.checkAssertionsWarnings { inherit (app) assertions warnings; } (
          handleUnfree (shellBundle app)
        );

      bundledApps = lib.mapAttrs (_: bundle) enabledApps;
      packagesWithNamespace = pkgs.callPackage (forge-lib.flakePackagesWithNamespace {
        namespace = "apps";
        derivations = bundledApps;
      }) { };
    in
    {
      # Output names are computed from the app configuration, not from
      # `bundledApps`, to avoid evaluating every app when accessing `packages`.
      packages =
        packagesWithNamespace.packages
        // lib.concatMapAttrs (
          appName: app:
          let
            bundled = bundledApps.${appName};
          in
          lib.optionalAttrs app.services.runtimes.container.enable {
            "apps.${appName}.container" = bundled.container;
          }
          // lib.optionalAttrs app.programs.runtimes.program.enable {
            "apps.${appName}.program" = bundled.program;
          }
          // lib.optionalAttrs app.services.runtimes.nixos.enable { "apps.${appName}.vm" = bundled.vm; }
        ) enabledApps;
    };
}
