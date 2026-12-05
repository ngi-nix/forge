{
  lib,
  ...
}:

{
  perSystem =
    {
      config,
      pkgs,
      ...
    }:
    let
      # Removing nested derivations so that `nix-eval-jobs --force-recurse`
      # run by `buildbot-nix` does not re-evaluate them as nested derivations.
      # Explanation: https://github.com/ngi-nix/infra/issues/50#issuecomment-6114094518
      subDrvs = [
        # All packages passthru attributes
        "env"
        "test"
        # All apps passthru attributes
        "container"
        "program"
        "services"
        "nixos"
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
        # Each `<program>.usage.json` file of a recipe is the JSON of the
        # `<program>.usage.kdl` file next to it.
        // {
          usage-specs =
            let
              specs = lib.filter (file: lib.hasSuffix ".usage.kdl" (toString file)) (
                lib.filesystem.listFilesRecursive ../recipes
              );
            in
            pkgs.runCommand "usage-specs"
              {
                nativeBuildInputs = [
                  pkgs.usage
                  pkgs.jq
                ];
              }
              ''
                ${lib.concatMapStrings (
                  kdl:
                  let
                    json = dirOf kdl + "/${lib.removeSuffix ".kdl" (baseNameOf kdl)}.json";
                  in
                  ''
                    usage generate json --file ${kdl} | jq --sort-keys . > generated.json
                    jq --sort-keys . ${json} > expected.json
                    if ! diff -u expected.json generated.json; then
                      echo "${json} is not the JSON of ${kdl}. Run \`usage generate json --file\` to make it again." >&2
                      exit 1
                    fi
                  ''
                ) specs}
                touch $out
              '';
        };
    };
}
