# Environment variables of a service process.
#
# The process gets the variables of `environment` and the variables of the app
# parameters that have an `environment`. The variables of the parameters are
# public: the user of a built service can see them and change them.
app:
{ config, lib, ... }:
let
  toEnvironmentValue = value: if lib.isBool value then lib.boolToString value else toString value;

  inherit (app) environmentParameters;

  conflicts = lib.attrNames (lib.intersectAttrs environmentParameters config.environment);
in
{
  options = {
    environment = lib.mkOption {
      type = lib.types.attrsOf (lib.types.coercedTo lib.types.int toString lib.types.str);
      default = { };
      description = ''
        Environment variables of the service.

        To let the user of a built service change a variable, use an app
        parameter with `environment` instead.
      '';
      example = lib.literalExpression ''
        {
          DEBUG = "1";
          PORT = app.parameters.port;
        }
      '';
    };

    environmentValues = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.attrsOf lib.types.str;
      default =
        assert lib.assertMsg (conflicts == [ ])
          "`process.environment` of the app `${app.name}` sets ${lib.concatStringsSep ", " conflicts}, which a parameter of the app also sets.";
        config.environment
        // lib.mapAttrs (_: parameter: toEnvironmentValue parameter.value) (
          lib.filterAttrs (_: parameter: parameter.value != null) environmentParameters
        );
      description = "Values of the environment variables that have a value.";
    };

    publicEnvironment = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.attrsOf lib.types.anything;
      default = environmentParameters;
      description = "Environment variables that the user of the service can change.";
    };

    publicEnvironmentSchema = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.attrsOf lib.types.anything;
      default = {
        "$schema" = "https://json-schema.org/draft/2020-12/schema";
        type = "object";
        properties = lib.mapAttrs (
          _: parameter:
          lib.filterAttrs (_: value: value != null) {
            inherit (parameter)
              description
              type
              enum
              ;
            default = parameter.value;
          }
        ) environmentParameters;
      };
      description = "JSON Schema of the environment variables that the user of the service can change.";
    };
  };
}
