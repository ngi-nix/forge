{
  self,
  lib,
  ...
}:

{
  perSystem =
    {
      config,
      pkgs,
      system,
      ...
    }:
    let
      # Removing nested derivations so that `nix-eval-jobs --force-recurse`
      # run by `nixbot` does not re-evaluate them as nested derivations.
      # Explanation: https://github.com/ngi-nix/infra/issues/50#issuecomment-6114094518
      subDrvs = [
        # All packages passthru attributes
        "env"
        "test"
        # All apps passthru attributes
        "container"
        "program"
        "services"
        "nixosModules"
        "test-programs"
        "test-services-container"
        "test-services-nixos"
        "vm"
      ];

      isRunnable = t: (t.script or "") != "" && !(t.broken or false);

      hasAppTests =
        app:
        (
          isRunnable app.test.services
          && (app.services.runtimes.container.enable || app.services.runtimes.nixos.enable)
        )
        || isRunnable app.test.programs;

      # Checks the templates provided by forge
      evalTemplate =
        name:
        let
          flake = import (../templates + "/${name}/flake.nix");
          outputs = flake.outputs {
            self = outputs;
            ngi-forge = self;
          };
        in
        outputs;

      providerTemplate = evalTemplate "provider";
      consumerTemplate = evalTemplate "consumer";
      developerTemplate = evalTemplate "developer";

      mkTemplateChecks =
        prefix: attrs:
        lib.mapAttrs' (
          name: drv: lib.nameValuePair "templates.${prefix}.${name}" (lib.removeAttrs drv subDrvs)
        ) attrs;
    in
    {
      checks =
        # Real derivations in config.packages (e.g. apps.${name}, apps.${name}.{program,container,vm}, pkgs.${name}, _forge.*).
        # Top-level sets like `apps` and `pkgs` do not have a `drvPath` attribute, hence filtered out.
        lib.concatMapAttrs (
          packageName: package:
          lib.optionalAttrs (lib.isDerivation package && package ? drvPath) {
            ${packageName} = lib.removeAttrs package subDrvs;
          }
        ) config.packages
        # Package tests
        // lib.concatMapAttrs (
          pkgName: pkg:
          let
            package = config.packages."pkgs.${pkgName}" or null;
          in
          lib.optionalAttrs (package != null && package ? test && lib.isDerivation package.test) {
            "pkgs.${pkgName}.test" = lib.removeAttrs package.test subDrvs;
          }
        ) (lib.filterAttrs (_: pkg: !pkg.broken && pkg.enable && !pkg.test.broken) config.forge.pkgs)
        # App tests (aggregate test linkFarm, only if runnable tests exist)
        // lib.concatMapAttrs (
          appName: app:
          let
            package = config.packages."apps.${appName}" or null;
          in
          lib.optionalAttrs
            (package != null && hasAppTests app && package ? test && lib.isDerivation package.test)
            {
              "apps.${appName}.test" = lib.removeAttrs package.test subDrvs;
            }
        ) (lib.filterAttrs (_: app: !app.broken && app.enable) config.forge.apps)
        # Dev shells
        // lib.concatMapAttrs (
          shellName: shell:
          lib.optionalAttrs (lib.isDerivation shell && shell ? drvPath) {
            "shells.${shellName}" = lib.removeAttrs shell subDrvs;
          }
        ) config.devShells
        // lib.optionalAttrs (providerTemplate.packages ? ${system}) (
          mkTemplateChecks "provider" {
            "_forge.ui" = providerTemplate.packages.${system}."_forge.ui";
            "pkgs.hello-nix" = providerTemplate.packages.${system}."pkgs.hello-nix";
            "pkgs.hello-web" = providerTemplate.packages.${system}."pkgs.hello-web";
            "apps.hello-nix.test" = providerTemplate.packages.${system}."apps.hello-nix".test;
            "apps.hello-web.test" = providerTemplate.packages.${system}."apps.hello-web".test;
            "apps.multi-component.test" = providerTemplate.packages.${system}."apps.multi-component".test;
          }
        )
        // lib.optionalAttrs (consumerTemplate.packages ? ${system}) (
          mkTemplateChecks "consumer" {
            "pkgs.himalaya" = consumerTemplate.packages.${system}."pkgs.himalaya";
            "apps.himalaya.test" = consumerTemplate.packages.${system}."apps.himalaya".test;
          }
        )
        // lib.optionalAttrs (developerTemplate.devShells ? ${system}) (
          mkTemplateChecks "developer" {
            "shells.default" = developerTemplate.devShells.${system}.default;
          }
        )
        # Each `<name>.env.json` file of a recipe is the JSON of the
        # `<name>.env.schema` file next to it.
        // {
          env-specs =
            let
              schemas = lib.filter (file: lib.hasSuffix ".env.schema" (toString file)) (
                lib.filesystem.listFilesRecursive ../recipes
              );
            in
            pkgs.runCommand "env-specs"
              {
                nativeBuildInputs = [
                  (pkgs.callPackage ./develop/commands/maintenance/env-spec { })
                  pkgs.jq
                ];
              }
              ''
                ${lib.concatMapStrings (
                  schema:
                  let
                    json = dirOf schema + "/${lib.removeSuffix ".schema" (baseNameOf schema)}.json";
                  in
                  ''
                    install -m 644 ${schema} generated.env.schema
                    env-spec generated.env.schema
                    jq --sort-keys . generated.env.json > generated.json
                    jq --sort-keys . ${json} > expected.json
                    if ! diff -u expected.json generated.json; then
                      echo "${json} is not the JSON of ${schema}. Run \`env-spec\` to make it again." >&2
                      exit 1
                    fi
                  ''
                ) schemas}
                touch $out
              '';
        };
    };
}
