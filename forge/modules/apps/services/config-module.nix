# Configuration files of a service process from modules of the program.
#
# The inputs have the format of a `config-files.nix` file for
# `forge/upstream/pkgs/pkgs-lib/config-files.nix`. Thus, the modules of a
# package in Nixpkgs can give the configuration files of a service.
#
# Each enabled file in `portable.files` is an item of `configData`.
# `configModule.settings` makes the fields of a file public. The option has the
# fields of the file as its value, as the `settings` option of RFC 42.
# `publicConfig` describes the fields. `configModule.schemas` adds a JSON Schema
# of the file from the source of the program, for the fields that the options
# do not declare.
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

  # The schema `root` without its `definitions` and `$defs`: each `$ref` to a
  # definition gets the keywords of the definition. The other keywords of the
  # schema with the `$ref` replace the keywords of the definition. Thus, the
  # properties of the options merge with the properties of the definitions.
  # The draft-07 keyword `dependencies` with lists becomes `dependentRequired`.
  inlineDefinitions =
    target: root:
    let
      definitions = (root.definitions or { }) // (root."$defs" or { });
      definition =
        ref:
        let
          name = lib.removePrefix "#/$defs/" (lib.removePrefix "#/definitions/" ref);
        in
        definitions.${name}
          or (throw "configModule.schemas.\"${target}\": the schema has no definition for the `$ref` `${ref}`.");
      inline =
        schema:
        if lib.isList schema then
          map inline schema
        else if !lib.isAttrs schema then
          schema
        else if schema ? "$ref" then
          inline (definition schema."$ref") // inline (removeAttrs schema [ "$ref" ])
        else if schema ? dependencies && lib.all lib.isList (lib.attrValues schema.dependencies) then
          inline (removeAttrs schema [ "dependencies" ]) // { dependentRequired = schema.dependencies; }
        else
          lib.mapAttrs (_: inline) schema;
    in
    inline (
      removeAttrs root [
        "$id"
        "$defs"
        "definitions"
      ]
    );

  # True if a schema of JSON type `branch` can have a value of JSON type
  # `type`.
  typesAgree =
    type: branch:
    type == branch
    ||
      lib.elem
        [ type branch ]
        [
          [
            "integer"
            "number"
          ]
          [
            "number"
            "integer"
          ]
        ];

  # The schema `lower` with only the branches of its `oneOf` and `anyOf` that
  # agree with the `type` of `upper`. A branch without `type` agrees. If one
  # branch agrees, it replaces the keyword. If no branch agrees, the keyword
  # goes. For example, an option of type `str` keeps only the string branch of
  # a schema that also accepts a list.
  narrowBranches =
    lower: upper:
    lib.foldl'
      (
        schema: keyword:
        let
          branches = lib.filter (
            branch:
            !(branch ? type)
            || lib.any (type: lib.any (typesAgree type) (lib.toList branch.type)) (lib.toList upper.type)
          ) schema.${keyword};
          rest = removeAttrs schema [ keyword ];
        in
        if !(upper ? type && lib.isList (schema.${keyword} or null)) then
          schema
        else if branches == [ ] then
          rest
        else if lib.length branches == 1 then
          mergeSchemas rest (lib.head branches)
        else
          rest // { ${keyword} = branches; }
      )
      lower
      [
        "oneOf"
        "anyOf"
      ];

  # The schema `upper` with the properties of `lower` that `upper` does not
  # have. The other keywords of `upper` replace the keywords of `lower`. If the
  # two schemas have `additionalProperties` or `items` as schemas, these merge
  # in the same way. The `oneOf` and `anyOf` of `lower` keep only the branches
  # that agree with the `type` of `upper` (`narrowBranches`).
  mergeSchemas =
    lower': upper:
    let
      lower = narrowBranches lower' upper;
    in
    lower
    // upper
    // lib.genAttrs (lib.filter
      (keyword: lib.isAttrs (lower.${keyword} or null) && lib.isAttrs (upper.${keyword} or null))
      [
        "additionalProperties"
        "items"
      ]
    ) (keyword: mergeSchemas lower.${keyword} upper.${keyword})
    // lib.optionalAttrs (lower ? properties || upper ? properties) {
      properties =
        lib.zipAttrsWith
          (
            _: schemas:
            if lib.length schemas == 1 then lib.head schemas else lib.foldl' mergeSchemas { } schemas
          )
          [
            (lower.properties or { })
            (upper.properties or { })
          ];
    };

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
          schema = mergeSchemas (inlineDefinitions target (cfg.schemas.${target} or { })) (
            schema.properties.value
            // lib.intersectAttrs {
              "$schema" = null;
              "$defs" = null;
            } schema
          );
          value = lib.getAttrFromPath path evaluation.config;
          inherit (config.configData.${target}) format;
          option = path;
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

      schemas = mkOption {
        type = types.attrsOf (types.attrsOf types.anything);
        default = { };
        description = ''
          JSON Schema of each file in `settings`, for example from the source
          of the program or from SchemaStore. The attribute name is the path of
          the file. Each `$ref` to the `definitions` or `$defs` of the schema
          gets the keywords of the definition.
          The JSON Schema of the option replaces the keywords of this schema,
          and adds to its properties. The subschemas in `additionalProperties`
          and `items` merge in the same way, for example for an option of type
          `attrsOf` or `listOf`. A `oneOf` or `anyOf` of this schema keeps
          only the branches that agree with the `type` of the option. Thus,
          the form shows the fields that the options do not declare, with the
          types of the options.

          The command `config-schema` of the development shell makes the
          schema of a Go program, or downloads the schema from SchemaStore.
        '';
        example = lib.literalExpression ''{ "config.toml" = lib.importJSON ./config.toml.schema.json; }'';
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
      default =
        let
          unknown = lib.attrNames (removeAttrs cfg.schemas (lib.attrNames cfg.settings));
        in
        lib.throwIf (unknown != [ ])
          "configModule.schemas: the files ${lib.concatStringsSep ", " unknown} are not in `configModule.settings`."
          (lib.mapAttrs toPublic cfg.settings);
      description = ''
        Fields of each file in `configModule.settings`: `schema` is the JSON
        Schema of the fields, `value` is the value in the built file, `format`
        is the format of the file, and `option` is the path of the option in
        the config module. The attribute name is the path of the file.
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
