# Configuration of dutagent, as a module that maps the options to the file that
# dutagent reads with `-c`.
#
# See <https://github.com/BlindspotSoftware/dutctl/blob/main/docs/dutagent-config.md>.
# Non-module dependencies. `pkgs.configFiles` gives them.
{ formats }:

{ config, lib, ... }:
let
  inherit (lib) mkOption types;

  format = formats.yaml { };

  module = types.submodule {
    freeformType = format.type;
    options = {
      module = mkOption {
        type = types.str;
        description = "Name of the module, for example `dummy-status`.";
      };

      passthrough = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Give the input and output of the client to this module. A command can
          have one passthrough module. A passthrough module has no `args`.
        '';
      };

      args = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Arguments of the module. `\${name}` is the value of the argument `name` of the command.";
      };

      "with" = mkOption {
        type = format.type;
        default = { };
        description = "Options of the module. Each module has different options.";
      };
    };
  };

  command = types.submodule {
    freeformType = format.type;
    options = {
      desc = mkOption {
        type = types.str;
        default = "";
        description = "Description of the command.";
      };

      args = mkOption {
        type = types.listOf (
          types.submodule {
            options = {
              name = mkOption {
                type = types.str;
                description = "Name of the argument.";
              };

              desc = mkOption {
                type = types.str;
                default = "";
                description = "Description of the argument.";
              };
            };
          }
        );
        default = [ ];
        description = "Arguments of the command, in the sequence that the client gives them. A command with a passthrough module has no arguments.";
      };

      uses = mkOption {
        type = types.nonEmptyListOf module;
        description = "Modules that do the command, in sequence.";
      };
    };
  };

  device = types.submodule {
    freeformType = format.type;
    options = {
      desc = mkOption {
        type = types.str;
        default = "";
        description = "Description of the device.";
      };

      cmds = mkOption {
        type = types.attrsOf command;
        description = "Commands of the device. A device has one or more commands.";
      };
    };
  };
in
{
  options.settings = mkOption {
    type = types.submodule {
      freeformType = format.type;
      options.devices = mkOption {
        type = types.attrsOf device;
        description = "Devices under test that the agent controls. The agent has one or more devices.";
      };
    };
    description = "Configuration of dutagent.";
  };

  config.portable.files."dutagent/config.yaml".source = format.generate "config.yaml" config.settings;
}
