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
# The user of a built container can replace a file with a mount at
# `/config/<path>`. A user interface can use `publicConfig` to make the file.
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
        Schema of the fields, `value` is the value in the built file, and
        `format` is the format of the file. The attribute name is the path of
        the file.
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
