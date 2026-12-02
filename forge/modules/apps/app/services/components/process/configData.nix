# Parameters and secrets in configuration files, added to the `configData`
# entries of nixpkgs' `lib/services/config-data.nix`.
{ app, pkgs }:
{ lib, ... }:
{
  options.configData = lib.mkOption {
    type = lib.types.lazyAttrsOf (
      lib.types.submodule (
        { config, ... }:
        let
          # Parameter value as text in the file (`toString true` would be "1").
          toText = value: if lib.isBool value then lib.boolToString value else toString value;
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
              placeholder in the file is replaced with the secret.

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
