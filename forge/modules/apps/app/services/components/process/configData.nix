# Parameters and secrets in configuration files, added to the `configData`
# entries of nixpkgs' `lib/services/config-data.nix`.
{
  app,
  component,
  forge-lib,
  pkgs,
}:
{ lib, ... }:
{
  options.configData = lib.mkOption {
    type = lib.types.lazyAttrsOf (
      lib.types.submodule (
        { config, ... }:
        let
          # Names of `__<secret-name>__` placeholders in the file. Read only if the
          # file has secrets, to not read data files.
          secretPlaceholders = lib.optionals (config.secrets != [ ]) (
            lib.pipe config.source [
              lib.readFile
              (lib.split "__([A-Za-z0-9_-][A-Za-z0-9_.-]*)__")
              (lib.filter lib.isList)
              lib.concatLists
              lib.unique
            ]
          );
          unknownSecrets = lib.subtractLists config.secrets secretPlaceholders;

          unknownParameters = lib.filter (parameter: !app.parameterValues ? ${parameter}) (
            config.parameters ++ config.runtimeParameters
          );

          # Each parameter is substituted only when the app is built, or only when
          # the service starts (with `runtime = true`).
          runtimeParametersInParameters = lib.filter (
            parameter: app.runtimeParameters ? ${parameter}
          ) config.parameters;
          buildTimeParametersInRuntimeParameters = lib.filter (
            parameter: app.parameters ? ${parameter}
          ) config.runtimeParameters;

          # Values of the placeholders: the values of `parameters`, and the
          # references to the values of `runtimeParameters`, which the runtimes
          # replace when the service starts.
          placeholders =
            lib.genAttrs config.parameters (parameter: forge-lib.parameterToText app.parameters.${parameter})
            // lib.genAttrs config.runtimeParameters (parameter: app.runtimeParameters.${parameter});
        in
        {
          options.parameters = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = ''
              Names of app parameters to put into the file. Each `@<parameter>@`
              placeholder in the file is replaced with the parameter value when the
              app is built.
            '';
            example = [ "port" ];
          };

          options.runtimeParameters = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = ''
              Names of app parameters with `runtime = true` to put into the file with
              their values at runtime (see `apps.<name>.runtimeParameters`). Each
              `@<parameter>@` placeholder in the file is replaced when the service
              starts.

              The file is then copied instead of linked.
            '';
            example = [ "dbName" ];
          };

          options.secrets = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = ''
              Names of service secrets to put into the file. Each `__<secret-name>__`
              placeholder in the file is replaced with the secret. Placeholders of
              secrets which are not in this list are an error.

              The file is copied instead of linked, readable only by the service,
              and placeholders are replaced before each start of the service.
            '';
            example = [ "access-token" ];
          };

          options.finalSource = lib.mkOption {
            type = lib.types.path;
            internal = true;
            readOnly = true;
            default =
              assert lib.assertMsg (unknownParameters == [ ])
                "`configData.${config.path}` uses unknown parameters of the app `${app.name}`: ${lib.concatStringsSep ", " unknownParameters}. Available parameters: ${lib.concatStringsSep ", " (lib.attrNames app.parameterValues)}.";
              assert lib.assertMsg (runtimeParametersInParameters == [ ])
                "`configData.${config.path}.parameters` uses parameters of the app `${app.name}` with `runtime = true`: ${lib.concatStringsSep ", " runtimeParametersInParameters}. List them in `runtimeParameters`.";
              assert lib.assertMsg (buildTimeParametersInRuntimeParameters == [ ])
                "`configData.${config.path}.runtimeParameters` uses parameters of the app `${app.name}` without `runtime = true`: ${lib.concatStringsSep ", " buildTimeParametersInRuntimeParameters}. Set `runtime = true` in the parameters, or list them in `parameters`.";
              assert lib.assertMsg (lib.all (secret: component.secrets ? ${secret}) config.secrets)
                "`configData.${config.path}.secrets` uses an unknown secret of the component `${component.name}`, available secrets: ${lib.concatStringsSep ", " (lib.attrNames component.secrets)}.";
              assert lib.assertMsg (unknownSecrets == [ ])
                "`configData.${config.path}` contains secrets placeholders which are not substituted: ${lib.concatStringsSep ", " unknownSecrets}.";
              if placeholders == { } then config.source else pkgs.replaceVars config.source placeholders;
            defaultText = lib.literalMD "`source` with the `parameters` and `runtimeParameters` put into it";
            description = "Source file with the `parameters` and the references to the `runtimeParameters` put into it.";
          };
        }
      )
    );
  };
}
