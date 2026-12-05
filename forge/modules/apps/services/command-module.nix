# Command line of a service process from a module of the command.
#
# The module has the format of
# `forge/upstream/lib/modules/generic/command-line.nix` with
# `prefix = [ "portable" ]`. Thus, a module of a package in Nixpkgs can give the
# command line of a service.
#
# `commandModule.environment` makes options of the module public. Each item is an
# environment variable in `environment` with the description, type and value of
# the option, and with the flag of the option. Thus, the user of a built service
# can change the option at run time, and `process.argv` does not contain the
# flag.
{
  # Non-module arguments (`lib.modules.importApply`).
  module-schema,
}:
{ config, lib, ... }:
let
  inherit (lib) mkOption types;

  cfg = config.commandModule;

  evalCommand =
    extraModules:
    lib.evalModules {
      class = null;
      modules = cfg.modules ++ extraModules;
    };

  command = evalCommand [ ];

  # The flags of `commandModule.environment` come from `environment`.
  environmentModules = [
    {
      portable.flags = lib.mapAttrs' (
        _: item: lib.nameValuePair item.flag (lib.mkForce null)
      ) cfg.environment;
    }
  ];

  argv = (evalCommand environmentModules).config.portable.argv;

  escape = lib.replaceStrings [ "$" ] [ "$$" ];

  toVariable =
    name: item:
    let
      option =
        lib.attrByPath item.option
          (throw "environment variable `${name}`: the command module has no option `${lib.showOption item.option}`.")
          command.options;
      schema = module-schema.optionsToSchema { value = option; };
      property = schema.properties.value;
      type =
        if property ? enum then
          "string"
        else if
          lib.elem (property.type or null) [
            "string"
            "integer"
            "boolean"
          ]
        then
          property.type
        else
          throw "environment variable `${name}`: option `${lib.showOption item.option}` must be a string, an integer, a boolean or an enum, not: ${option.type.description}";
      value = lib.getAttrFromPath item.option command.config;
    in
    {
      description = lib.mkDefault (property.description or "${lib.showOption item.option}.");
      inherit type;
      default = value;
      enum = property.enum or null;
      flag = (command.config.portable.flagFormat item.flag).option;
    };
in
{
  options.commandModule = {
    modules = mkOption {
      type = types.listOf types.deferredModule;
      default = [ ];
      description = ''
        Modules of the command line of the service.

        The modules must give `portable.argv`, for example with
        `forge/upstream/lib/modules/generic/command-line.nix` and
        `prefix = [ "portable" ]`. If this is not empty, the modules give
        `command` and `argv`.
      '';
      example = lib.literalExpression ''
        [
          ./_upstream/commands/cdxgen.nix
          {
            package = pkgs.cdxgen;
            port = config.app.parameters.port;
          }
        ]
      '';
    };

    environment = mkOption {
      type = types.attrsOf (
        types.submodule (
          { name, ... }:
          {
            options = {
              option = mkOption {
                type = types.listOf types.str;
                description = "Attribute path of the option in the command module.";
                example = [ "port" ];
              };

              flag = mkOption {
                type = types.str;
                default = lib.last config.commandModule.environment.${name}.option;
                defaultText = lib.literalExpression "lib.last option";
                description = ''
                  Name of the flag in `portable.flags` that gets the value of
                  the option.
                '';
                example = "server-port";
              };
            };
          }
        )
      );
      default = { };
      description = ''
        Options of the command module that the user of a built service can
        change.

        The attribute name is the name of an environment variable. The
        variable is public, and its flag replaces the flag of the option in
        `argv`. The option must be a string, an integer, a boolean or an
        enum.
      '';
      example = {
        PORT = {
          option = [ "port" ];
        };
      };
    };
  };

  config = lib.mkIf (cfg.modules != [ ]) {
    command = lib.head argv;
    # `argv` of the module is not shell syntax. Thus, `$` is literal.
    argv = map escape (lib.tail argv);
    environment = lib.mapAttrs toVariable cfg.environment;
  };
}
