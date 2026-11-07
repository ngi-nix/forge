# Environment variables of a service process.
#
# A variable with a `description` is public: the user of a built service can
# see it and change it. If `flag` is set, `mkServiceRunner.nix` gives the value
# to the service as a flag, and an argument of a container with the same flag
# changes the value. Thus, a variable maps one option of the command line of the
# service to one value that the user can replace at run time.
{ config, lib, ... }:
let
  variableType = lib.types.submodule (
    { config, name, ... }:
    {
      options = {
        description = lib.mkOption {
          type = lib.types.nullOr lib.types.singleLineStr;
          default = null;
          description = ''
            Description of the variable for the user of the service.

            If this is not `null`, the variable is public: the user of the
            service can see it, for example in the UI, in the image labels and
            in the output of `--forge-help`.
          '';
        };

        type = lib.mkOption {
          type = lib.types.enum [
            "string"
            "integer"
            "boolean"
          ];
          default = "string";
          description = "JSON Schema type of the variable.";
        };

        default = lib.mkOption {
          type = lib.types.nullOr (
            if config.enum != null then
              lib.throwIf (config.type != "string")
                "environment variable `${name}`: `enum` needs `type = \"string\"`, not `${config.type}`."
                (lib.types.enum config.enum)
            else
              {
                string = lib.types.str;
                integer = lib.types.int;
                boolean = lib.types.bool;
              }
              .${config.type}
          );
          default = null;
          description = ''
            Value of the variable if the user does not set it.

            If this is `null`, the environment variable is not set by default.
          '';
        };

        enum = lib.mkOption {
          type = lib.types.nullOr (lib.types.listOf lib.types.str);
          default = null;
          description = "Permitted values of a variable of type `string`.";
        };

        flag = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            Command line flag that gets the value of the variable.

            The service gets this flag after `process.argv`. A variable that
            is empty or not set adds no flag. A variable of type `boolean`
            adds only the flag, and only if the value is `true`.

            A user can give this flag as an argument of the container, as
            `--flag value` or `--flag=value`. This value replaces the default
            value and the value of the environment variable, and the service
            gets the flag one time. A variable of type `boolean` accepts
            `--flag` and `--flag=false`.

            To let a user replace a value of the default command, put the value
            here and not in `process.argv`.
          '';
          example = "--base-url";
        };
      };
    }
  );

  toEnvironmentValue = value: if lib.isBool value then lib.boolToString value else toString value;
in
{
  options = {
    environment = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.coercedTo (lib.types.either lib.types.int lib.types.str) (value: {
          default = toString value;
        }) variableType
      );
      default = { };
      description = ''
        Environment variables of the service.

        A string or an integer is the value of the variable, for example
        `PORT = app.parameters.port`.

        Set `description` to show the variable to the user of the service, who
        can change it after build.

        The attribute name is the name of the environment variable.
      '';
      example = lib.literalExpression ''
        {
          DEBUG = "1";
          PORT = 8080;
          LOG_LEVEL = {
            description = "Verbosity of the service logs.";
            enum = [ "info" "debug" ];
            default = "info";
          };
          BASE_URL = {
            description = "Public URL of the service.";
            default = "http://localhost:8080";
            flag = "--base-url";
          };
        }
      '';
    };

    environmentValues = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.attrsOf lib.types.str;
      default = lib.mapAttrs (_: variable: toEnvironmentValue variable.default) (
        lib.filterAttrs (_: variable: variable.default != null) config.environment
      );
      description = "Values of the environment variables that have a default value.";
    };

    publicEnvironment = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.attrsOf lib.types.anything;
      default = lib.filterAttrs (_: variable: variable.description != null) config.environment;
      description = "Environment variables that have a description.";
    };

    publicEnvironmentSchema = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.attrsOf lib.types.anything;
      default = {
        "$schema" = "https://json-schema.org/draft/2020-12/schema";
        type = "object";
        properties = lib.mapAttrs (
          _: variable:
          lib.filterAttrs (_: value: value != null) {
            inherit (variable)
              description
              type
              default
              enum
              ;
            x-flag = variable.flag;
          }
        ) config.publicEnvironment;
      };
      description = "JSON Schema of the environment variables that have a description.";
    };
  };
}
