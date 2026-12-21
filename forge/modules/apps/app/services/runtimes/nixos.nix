{
  lib,
  forge-inputs,
  forgeImageVariants,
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

    # Outside of `result`, to be in the forge config of the UI.
    imageVariants = lib.mkOption {
      internal = true;
      type = with lib.types; listOf str;
      default = forgeImageVariants;
      defaultText = lib.literalMD "image variants of `image.modules` in a NixOS system without modules";
      description = ''
        Image variants supported by `nixos-rebuild build-image`.
        The images are available as `apps.<name>.images.<variant>`.
        The default comes from one NixOS evaluation for all the apps.
        If the app adds variants to `image.modules`, set this option.
      '';
    };

    result = {
      build = lib.mkOption {
        internal = true;
        readOnly = true;
        type = lib.types.package;
        description = "NixOS virtual machine which runs the app (`vm` output).";
      };

      modules = lib.mkOption {
        internal = true;
        readOnly = true;
        type = lib.types.attrsOf lib.types.deferredModule;
        description = "NixOS modules of the virtual machine, by name.";
      };

      nixosModule = lib.mkOption {
        internal = true;
        readOnly = true;
        type = lib.types.deferredModule;
        description = "NixOS module of the app for deployments (`nixosModules.default` output).";
      };

      eval = lib.mkOption {
        internal = true;
        readOnly = true;
        type = lib.types.raw;
        description = "NixOS evaluation of the virtual machine.";
      };

      images = lib.mkOption {
        internal = true;
        readOnly = true;
        type = with lib.types; lazyAttrsOf package;
        description = "NixOS disk images of the app, as built by `nixos-rebuild build-image` (`images` output).";
      };

      imageEval = lib.mkOption {
        internal = true;
        readOnly = true;
        type = lib.types.raw;
        description = "NixOS evaluation of the disk images, without the virtual machine modules.";
      };

      # HACK:
      # Prevent toJSON from attempting to convert the results, which contain
      # a whole NixOS evaluation (`eval`).
      __toString = lib.mkOption {
        internal = true;
        readOnly = true;
        type = with lib.types; functionTo str;
        default = self: "nixos";
      };
    };
  };

  config.result = {
    build = config.result.eval.config.system.build.vm;

    images = config.result.imageEval.config.system.build.images;

    modules = {
      base = import ./nixos/modules/base.nix args;
      general = import ./nixos/modules/general.nix args;
      trial = import ./nixos/modules/trial.nix args;
      firewall = import ./nixos/modules/firewall.nix args;
      setup = import ./nixos/modules/setup.nix args;
      services = import ./nixos/modules/services.nix args;
      secrets = import ./nixos/modules/secrets.nix args;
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

    nixosModule = {
      imports = [
        config.result.modules.firewall
        config.result.modules.setup
        config.result.modules.services
        config.result.modules.secrets
        config.result.modules.packages
        config.result.modules.nixosConfig
        config.result.modules.resources
        config.result.modules.hosts
      ];
    };

    eval = forge-inputs.nixpkgs.lib.nixosSystem {
      inherit system;
      modules = lib.attrValues config.result.modules;
    };

    # Do not use the modules of the virtual machine (for example the default
    # credentials of `general.nix` and the default secrets of `trial.nix`),
    # because the images can go on public networks.
    imageEval = forge-inputs.nixpkgs.lib.nixosSystem {
      inherit system;
      modules = [
        config.result.modules.base
        config.result.nixosModule
        (lib.optionalAttrs app.services.reverseProxy.enable {
          # The images have no domain. Use a self-signed certificate.
          forge.apps.${app.name}.reverseProxy.orderCertificate = false;
        })
      ];
    };
  };
}
