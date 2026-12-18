{
  lib,
  forge-inputs,
  config,
  system,
  app,
  ...
}@args:
let
  enabledResources = app.services.result.enabledResources;
in
{
  options = {
    enable = lib.mkEnableOption "NixOS runtime";

    setup = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = ''
        Script to run once at system startup.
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
        NixOS runtime specific configuration.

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

    # Outside of `result`, to be in the forge config of the UI.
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
              config.result.nixosModule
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

    result = {
      modules = lib.mkOption {
        internal = true;
        readOnly = true;
        type = lib.types.attrsOf lib.types.deferredModule;
        description = "NixOS modules for the application's services and extra configuration.";
      };

      eval = lib.mkOption {
        internal = true;
        readOnly = true;
        type = with lib.types; lazyAttrsOf (either attrs anything);
        description = "NixOS system evaluation.";
      };

      build = lib.mkOption {
        internal = true;
        readOnly = true;
        type = lib.types.package;
        default = config.result.eval.config.system.build.vm;
        description = "NixOS Virtual Machine.";
      };

      nixosModule = lib.mkOption {
        internal = true;
        readOnly = true;
        type = lib.types.deferredModule;
        description = "Final application NixOS module exposed as packages.\${system}.apps.\${app}.nixosModules.default.";
      };

      # HACK:
      # Prevent toJSON from attempting to convert the `eval` option,
      # which won't work because it's a whole NixOS evaluation.
      __toString = lib.mkOption {
        internal = true;
        readOnly = true;
        type = with lib.types; functionTo str;
        default = self: "nixos-vm-config";
      };
    };
  };

  config = {
    result.modules = {
      general = import ./nixos/modules/general.nix args;
      trial = import ./nixos/modules/trial.nix args;
      firewall = import ./nixos/modules/firewall.nix args;
      setup = import ./nixos/modules/setup.nix args;
      services = import ./nixos/modules/services.nix args;
      secrets = import ./nixos/modules/secrets.nix args;
      certificates = import ./nixos/modules/certificates.nix args;
      virt = import ./nixos/modules/virt.nix args;
      nixosConfig = config.nixosConfig;
      packages = {
        environment.systemPackages = config.packages;
      };
      resources = {
        imports = map (resource: resource.nixosConfig) (lib.attrValues enabledResources);
      };
      # Resolve component and resource names, as in the container network
      hosts = {
        networking.extraHosts =
          let
            componentNames = lib.attrNames app.services.components;
            resourceNames = lib.attrNames enabledResources;
          in
          lib.concatMapStringsSep "\n" (name: "127.0.0.1 ${name}") (componentNames ++ resourceNames);
      };
    };

    result.nixosModule = {
      imports = [
        config.result.modules.firewall
        config.result.modules.setup
        config.result.modules.services
        config.result.modules.secrets
        config.result.modules.certificates
        config.result.modules.packages
        config.result.modules.nixosConfig
        config.result.modules.resources
        config.result.modules.hosts
      ];
    };

    result.eval = forge-inputs.nixpkgs.lib.nixosSystem {
      inherit system;
      modules = lib.attrValues config.result.modules;
    };
  };
}
