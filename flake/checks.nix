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

      enabledApps = lib.filterAttrs (_: app: !app.broken && app.enable) config.forge.apps;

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

          # Each `<name>.env.json` file of a recipe is the JSON of the
          # `<name>.env.schema` file next to it.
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

          # Each usage spec and JSON Schema of a recipe records the version of
          # the package that it comes from: a `// ... from the source of
          # <package> <version>.` comment in the KDL file, or the `$comment` of
          # the JSON Schema. The check fails when the package has a different
          # version, because the command line or the configuration file can
          # be different.
          spec-versions =
            let
              files = lib.filter (
                file: lib.hasSuffix ".usage.kdl" (toString file) || lib.hasSuffix ".schema.json" (toString file)
              ) (lib.filesystem.listFilesRecursive ../recipes);

              record =
                file:
                if lib.hasSuffix ".schema.json" (toString file) then
                  (lib.importJSON file)."$comment" or ""
                else
                  lib.findFirst (lib.hasPrefix "//") "" (
                    lib.filter (line: builtins.match ".*from the source of .*" line != null) (
                      lib.splitString "\n" (builtins.readFile file)
                    )
                  );

              problem =
                file:
                let
                  name = lib.removePrefix (toString ../. + "/") (toString file);
                  text = record file;
                  source = builtins.match ".*from the source of ([^ ]+) ([^ ]+)\\." text;
                  command = builtins.match ".*Made by `(.*)` from the source of.*" text;
                  package = lib.elemAt source 0;
                  recorded = lib.elemAt source 1;
                  current = config.packages."pkgs.${package}".version or null;
                  remedy =
                    if command != null then
                      "Run `${lib.head command}` in `${dirOf name}`."
                    else
                      "Compare the file with the source of ${package} ${current}, and change the version in the file.";
                in
                if source == null then
                  [ "${name}: the file does not record the version of its package." ]
                else if current == null then
                  [ "${name}: the package `pkgs.${package}` does not exist." ]
                else
                  lib.optional (recorded != current)
                    "${name}: the file is from ${package} ${recorded}, but the package is ${package} ${current}. ${remedy}";

              problems = lib.concatMap problem files;
            in
            pkgs.runCommand "spec-versions" { } (
              if problems == [ ] then
                "touch $out"
              else
                ''
                  printf '%s\n' ${lib.escapeShellArgs problems} >&2
                  exit 1
                ''
            );

          # The UI makes the form of a configuration file of
          # `process.publicConfig` from its JSON Schema `schema`. For each file
          # with a `format`, the check makes sure that the data of the built
          # file is valid for the schema, and that each `oneOf` or `anyOf` of
          # the schema agrees with its `type`.
          config-schemas =
            let
              files = lib.concatLists (
                lib.mapAttrsToList (
                  appName: app:
                  lib.concatLists (
                    lib.mapAttrsToList (
                      componentName: component:
                      lib.mapAttrsToList (path: file: {
                        name = "${appName}/${componentName}/${path}";
                        schema = pkgs.writeText "schema.json" (builtins.toJSON file.schema);
                        built = component.process.configData.${path}.source;
                        inherit (file) format;
                      }) (lib.filterAttrs (_: file: file.format != null) component.process.publicConfig)
                    ) app.services.components
                  )
                ) enabledApps
              );
              validate = pkgs.writeText "validate.py" ''
                import datetime, json, sys, tomllib
                import jsonschema, yaml

                name, schema, built, format = sys.argv[1:]

                # TOML and YAML have dates and times. JSON has strings.
                def plain(value):
                    if isinstance(value, dict):
                        return {key: plain(item) for key, item in value.items()}
                    if isinstance(value, list):
                        return [plain(item) for item in value]
                    if isinstance(value, (datetime.date, datetime.time)):
                        return value.isoformat()
                    return value

                with open(built, "rb") as file:
                    data = {"json": json.load, "toml": tomllib.load, "yaml": yaml.safe_load}[format](file)
                with open(schema) as file:
                    schema = json.load(file)
                errors = list(jsonschema.validators.validator_for(schema)(schema).iter_errors(plain(data)))
                for error in errors:
                    path = "/".join(str(part) for part in error.absolute_path)
                    print(f"{name}: /{path}: {error.message}", file=sys.stderr)

                # A form shows a schema with `type` and a `oneOf` or `anyOf`
                # as two fields. Thus, each branch must agree with `type`.
                def types(schema):
                    found = schema["type"] if isinstance(schema["type"], list) else [schema["type"]]
                    return set(found) | ({"integer", "number"} if {"integer", "number"} & set(found) else set())
                def conflicts(schema, path=""):
                    if isinstance(schema, list):
                        return [conflict for index, item in enumerate(schema) for conflict in conflicts(item, f"{path}/{index}")]
                    if not isinstance(schema, dict):
                        return []
                    found = [
                        f"{path}/{keyword}/{index}"
                        for keyword in ["oneOf", "anyOf"]
                        if "type" in schema and isinstance(schema.get(keyword), list)
                        for index, branch in enumerate(schema[keyword])
                        if isinstance(branch, dict) and "type" in branch and not types(schema) & types(branch)
                    ]
                    return found + [conflict for key, item in schema.items() for conflict in conflicts(item, f"{path}/{key}")]
                for conflict in conflicts(schema):
                    print(f"{name}: schema {conflict}: the branch does not agree with the `type` of the schema.", file=sys.stderr)
                sys.exit(1 if errors or conflicts(schema) else 0)
              '';
            in
            pkgs.runCommand "config-schemas"
              {
                nativeBuildInputs = [
                  (pkgs.python3.withPackages (ps: [
                    ps.jsonschema
                    ps.pyyaml
                  ]))
                ];
              }
              ''
                status=0
                ${lib.concatMapStrings (file: ''
                  python3 ${validate} ${
                    lib.escapeShellArgs [ file.name ]
                  } ${file.schema} ${file.built} ${file.format} || status=1
                '') files}
                if [ "$status" != 0 ]; then
                  echo "A JSON Schema in \`process.publicConfig\` has a conflict, or the data of a built file is not valid for it." >&2
                  exit 1
                fi
                touch $out
              '';
        };
    };
}
