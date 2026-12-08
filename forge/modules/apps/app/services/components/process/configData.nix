# Parameters and secrets in configuration files, added to the `configData`
# entries of nixpkgs' `lib/services/config-data.nix`.
{
  app,
  component,
  pkgs,
}:
{ lib, ... }:
{
  options.configData = lib.mkOption {
    type = lib.types.lazyAttrsOf (
      lib.types.submodule (
        { config, ... }:
        let
          # Parameter value as text in the file (`toString true` would be "1").
          toText = value: if lib.isBool value then lib.boolToString value else toString value;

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

          exportedParameters = lib.mapAttrsToList (
            _: parameter: parameter.parameter
          ) app.environmentParameters;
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
              assert lib.assertMsg (lib.all (parameter: app.parameters ? ${parameter}) config.parameters)
                "`configData.${config.path}.parameters` uses an unknown parameter of the app `${app.name}`, available parameters: ${lib.concatStringsSep ", " (lib.attrNames app.parameters)}.";
              # The user can change these parameters at run time, which does not change the file.
              assert lib.assertMsg (lib.all (parameter: !lib.elem parameter exportedParameters) config.parameters)
                "`configData.${config.path}.parameters` uses a parameter of the app `${app.name}` that has an `environment`. Use the environment variable in the file or in the service instead.";
              assert lib.assertMsg (lib.all (secret: component.secrets ? ${secret}) config.secrets)
                "`configData.${config.path}.secrets` uses an unknown secret of the component `${component.name}`, available secrets: ${lib.concatStringsSep ", " (lib.attrNames component.secrets)}.";
              assert lib.assertMsg (unknownSecrets == [ ])
                "`configData.${config.path}` contains secrets placeholders which are not substituted: ${lib.concatStringsSep ", " unknownSecrets}.";
              if config.parameters == [ ] then
                config.source
              else
                pkgs.replaceVars config.source (
                  lib.genAttrs config.parameters (parameter: toText app.parameters.${parameter})
                );
            defaultText = lib.literalMD "`source` with the `parameters` put into it";
            description = "Source file with the `parameters` put into it.";
          };
        }
      )
    );
  };
}
