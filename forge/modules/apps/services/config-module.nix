# Configuration files of a service process from modules of the program.
#
# The inputs have the format of a `config-files.nix` file for
# `forge/upstream/pkgs/pkgs-lib/config-files.nix`. Thus, the modules of a
# package in Nixpkgs can give the configuration files of a service.
#
# Each enabled file in `portable.files` is an item of `configData`.
# `configModule.settings` makes the fields of a file public. The option has the
# fields of the file as its value, as the `settings` option of RFC 42.
# `publicConfig` describes the fields.
#
# The user of a built service can change a field with its flag (see
# `flag-name.nix`) or with `--forge-set`. Each field that the module declares,
# also in a declared submodule, has a flag. A field of a freeform type has no
# flag, thus only `--forge-set` can change it.
{
  # Non-module arguments (`lib.modules.importApply`).
  module-schema,
  configFiles,
}:
{ config, lib, ... }:
let
  inherit (lib) mkOption types;

  cfg = config.configModule;

  evaluation = lib.evalModules {
    modules = [ (configFiles cfg.inputs).module ] ++ cfg.modules;
  };

  files = lib.filterAttrs (_: file: file.enable) evaluation.config.portable.files;

  targets = lib.mapAttrsToList (_: file: file.target) files;

  flagName = import ./flag-name.nix lib;

  # The flags of the declared fields in a JSON Schema. `kind` tells how the
  # runner reads the value of a flag: `string` uses the value as it is,
  # `boolean` needs no value for `true`, and `yaml` parses the value as YAML.
  fieldFlags =
    path: schema:
    lib.concatLists (
      lib.mapAttrsToList (
        name: property:
        if property ? properties then
          fieldFlags (path ++ [ name ]) property
        else
          [
            (lib.nameValuePair (flagName (path ++ [ name ])) {
              field = path ++ [ name ];
              kind =
                if
                  property.type or null == "string"
                  || (property ? enum && property.type or null == null && lib.all lib.isString property.enum)
                then
                  "string"
                else if property.type or null == "boolean" then
                  "boolean"
                else
                  "yaml";
            })
          ]
      ) (schema.properties or { })
    );

  toPublic =
    target: path:
    let
      option =
        lib.attrByPath path
          (throw "configuration file `${target}`: the config module has no option `${lib.showOption path}`.")
          evaluation.options;
    in
    lib.throwIfNot (lib.elem target targets)
      "configuration file `${target}`: the config module has no such file in `portable.files`. Files: ${lib.concatStringsSep ", " targets}"
      (
        let
          schema = module-schema.optionsToSchema { value = option; };
        in
        {
          schema =
            schema.properties.value
            // lib.intersectAttrs {
              "$schema" = null;
              "$defs" = null;
            } schema;
          value = lib.getAttrFromPath path evaluation.config;
          flags = lib.listToAttrs (fieldFlags [ ] schema.properties.value);
          inherit (config.configData.${target}) format;
        }
      );
in
{
  options = {
    configModule = {
      inputs = mkOption {
        type = types.nullOr (types.attrsOf types.raw);
        default = null;
        description = ''
          Inputs of `configFiles`, as in a `config-files.nix` file. If this is
          not `null`, the modules give `configData`.
        '';
        example = lib.literalExpression "import ./_upstream/config-files.nix";
      };

      modules = mkOption {
        type = types.listOf types.deferredModule;
        default = [ ];
        description = "More modules of the configuration, for example values of the options.";
        example = lib.literalExpression ''
          [ { settings.server.addr = ":''${toString config.app.parameters.port}"; } ]
        '';
      };

      settings = mkOption {
        type = types.attrsOf (types.listOf types.str);
        default = { };
        description = ''
          Configuration files that the user of a built service can change.

          The attribute name is the `target` of a file in `portable.files`. The
          value is the attribute path of the option that has the fields of the
          file as its value.
        '';
        example = {
          "config.toml" = [ "settings" ];
        };
      };
    };

    publicConfig = mkOption {
      internal = true;
      readOnly = true;
      type = types.attrsOf types.anything;
      default = lib.mapAttrs toPublic cfg.settings;
      description = ''
        Fields of each file in `configModule.settings`: `schema` is the JSON
        Schema of the fields, `value` is the value in the built file,
        `flags` gives the field (`field`, an attribute path) of each flag and
        how the runner reads the value (`kind`: `string`, `boolean` or `yaml`),
        and `format` is the format of the file. The attribute name is the path
        of the file.
      '';
    };
  };

  config = lib.mkIf (cfg.inputs != null) {
    configData = lib.mapAttrs' (
      _: file:
      lib.nameValuePair file.target {
        path = file.target;
        inherit (file) source;
      }
    ) files;
  };
}
