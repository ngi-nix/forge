# Builds what the NixOS runtime produces for an app: the NixOS module for
# deployments, and the virtual machine which runs it.
#
# `config` is the NixOS runtime configuration
# (`apps.<name>.services.runtimes.nixos`).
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

  modules = {
    general = lib.modules.importApply ./modules/general.nix args;
    trialOption = lib.modules.importApply ./modules/trial.nix args;
    # Systems which try the app: the NixOS VM and tests.
    trial = {
      forge.apps.${app.name}.trial = true;
    };
    firewall = lib.modules.importApply ./modules/firewall.nix args;
    setup = lib.modules.importApply ./modules/setup.nix args;
    services = lib.modules.importApply ./modules/services.nix args;
    secrets = lib.modules.importApply ./modules/secrets.nix args;
    virt = lib.modules.importApply ./modules/virt.nix args;
    nixosConfig = config.nixosConfig;
    packages = {
      environment.systemPackages = config.packages;
    };
    resources = {
      imports = map (resource: resource.nixosConfig) (lib.attrValues enabledResources);
    };
    # HTTPS reverse proxy, in the `reverse-proxy` resource.
    reverseProxy = {
      imports = lib.optional app.services.reverseProxy.enable (
        lib.modules.importApply ../lib/reverse-proxy/nginx.nix { inherit app lib; }
      );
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

  eval = forge-inputs.nixpkgs.lib.nixosSystem {
    inherit system;
    modules = lib.attrValues modules;
  };
in
{
  # NixOS modules of the virtual machine, by name.
  inherit modules;

  # NixOS module of the app for deployments (`nixosModules.default` output).
  nixosModule = {
    imports = [
      modules.trialOption
      modules.firewall
      modules.setup
      modules.services
      modules.secrets
      modules.packages
      modules.nixosConfig
      modules.resources
      modules.hosts
      modules.reverseProxy
    ];
  };

  # NixOS evaluation of the virtual machine.
  inherit eval;

  # NixOS virtual machine which runs the app (`vm` output).
  build = eval.config.system.build.vm;
}
