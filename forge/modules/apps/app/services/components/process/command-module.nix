# Command line of a service process from a module of the command.
#
# The module has the format of
# `forge/upstream/lib/modules/generic/command-line.nix` with
# `prefix = [ "portable" ]`. Thus, a module of a package in Nixpkgs can give the
# command line of a service.
#
# `commandModule.environment` makes options of the module public. Each item is an
# environment variable of an app parameter with `environment`. In `argv`, the
# value of the flag of the option is a reference to the variable. Thus, the user
# of a built service can change the option at run time.
{
  # Non-module arguments (`lib.modules.importApply`).
  app,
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

  # The value of a flag of `commandModule.environment` in `argv`. It contains no
  # `$`, thus `escape` does not change it.
  placeholder = name: "@forge-environment:${name}@";

  # The flags of `commandModule.environment` refer to their variables.
  environmentModules = [
    {
      portable.flags = lib.mapAttrs' (
        name: item: lib.nameValuePair item.flag (lib.mkForce (placeholder name))
      ) cfg.environment;
    }
  ];

  escape = lib.replaceStrings [ "$" ] [ "$$" ];

  # `$NAME` expands at service start, see `mk-service-runner.nix`.
  toReferences = lib.replaceStrings (map placeholder (lib.attrNames cfg.environment)) (
    map (name: "\${${name}}") (lib.attrNames cfg.environment)
  );

  checkVariable =
    name: item:
    lib.throwIfNot (lib.hasAttrByPath item.option command.options)
      "environment variable `${name}`: the command module has no option `${lib.showOption item.option}`."
      lib.throwIfNot
      (app.environmentParameters ? ${name})
      "environment variable `${name}`: the app `${app.name}` has no parameter with `environment = \"${name}\"`.";

  argv = lib.foldr lib.id (evalCommand environmentModules).config.portable.argv (
    lib.mapAttrsToList checkVariable cfg.environment
  );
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

        The attribute name is the name of an environment variable. An app
        parameter must have this variable in `environment`. In `argv`, the
        value of the flag of the option is a reference to the variable.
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
    # `argv` of the module is not shell syntax. Thus, `$` is literal. Only the
    # values of the flags of `commandModule.environment` are references.
    argv = map (argument: toReferences (escape argument)) (lib.tail argv);
  };
}
