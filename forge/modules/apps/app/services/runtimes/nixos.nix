{
  lib,
  app,
  ...
}@args:
{
  options = {
    enable = lib.mkEnableOption "the NixOS runtime";

    setup = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = ''
        Script to run once at system startup, before the services.
        Use this option for one-off system preparation steps.
      '';
      example = ''
        # bash
        echo "Creating directory structure ..."
        mkdir --parents /var/lib/myservice/config /var/lib/myservice/db
      '';
    };

    packages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = ''
        List of packages available in the NixOS system.

        Use this option to add packages required by setup script.

        This is a convenience option equivalent to setting
        `nixosConfig.environment.systemPackages`.
      '';
      example = lib.literalExpression "[ pkgs.btop ]";
    };

    nixosConfig = lib.mkOption {
      type = with lib.types; deferredModule;
      default = { };
      description = ''
        NixOS configuration of the system, specific to the NixOS runtime.

        See the list of available
        [NixOS options](https://search.nixos.org/options) .
      '';
      example = lib.literalExpression ''
        {
          services.postgresql.authentication = '''
            local all all trust
          ''';
        }
      '';
    };

    vm = {
      cores = lib.mkOption {
        type = lib.types.int;
        default = 4;
        description = "Number of CPU cores available to VM.";
        example = 8;
      };
      diskSize = lib.mkOption {
        type = lib.types.int;
        default = 1024 * 4;
        description = "VM disk size in MiB.";
        example = 1024 * 10;
      };
      memorySize = lib.mkOption {
        type = lib.types.int;
        default = 1024 * 2;
        description = "VM memory size in MiB.";
        example = 1024 * 4;
      };
    };

    deployOptions = lib.mkOption {
      internal = true;
      readOnly = true;
      type = with lib.types; listOf (attrsOf str);
      default =
        let
          # Option declarations of the NixOS module of the app, without a full
          # NixOS evaluation (its other definitions are not checked).
          eval = lib.evalModules {
            modules = [
              (import ./nixos/results.nix (args // { runtime = args.config; })).deployment.nixosModule
              { _module.check = false; }
            ];
          };
        in
        map
          (option: {
            inherit (option) name;
            description = if option.description == null then "" else option.description;
          })
          (
            lib.filter (option: option.visible != false && !option.internal) (
              lib.optionAttrSetToDocList (eval.options.forge.apps.${app.name} or { })
            )
          );
      defaultText = lib.literalMD "NixOS system options used for deployment";
      description = ''
        NixOS system options of the app (`forge.apps.<name>`) used for deployment.
      '';
    };
  };
}
