# Builds what the NixOS runtime produces for an app. There are two parts:
#
# - `deployment`: the NixOS module of the app, for real servers (`./modules`).
# - `trial`: the virtual machine and the module used by tests, for trying the
#   app with insecure defaults (`./trial`).
#
# `runtime` is the NixOS runtime configuration
# (`apps.<name>.services.runtimes.nixos`).
{
  lib,
  forge-inputs,
  runtime,
  system,
  app,
  ...
}@args:
let
  enabledResources = app.services.derived.enabledResources;

  # NixOS module of the app (`nixosModules.default` output).
  nixosModule = {
    imports = [
      (lib.modules.importApply ../modules/trial.nix args)
      (lib.modules.importApply ./modules/firewall.nix args)
      (lib.modules.importApply ./modules/setup.nix args)
      (lib.modules.importApply ./modules/services.nix args)
      (lib.modules.importApply ./modules/secrets.nix args)
      runtime.nixosConfig
      { environment.systemPackages = runtime.packages; }
      { imports = map (resource: resource.nixosConfig) (lib.attrValues enabledResources); }
      # Resolve component and resource names, as in the container network
      {
        networking.extraHosts =
          let
            componentNames = lib.attrNames app.services.components;
            resourceNames = lib.attrNames enabledResources;
          in
          lib.concatMapStringsSep "\n" (name: "127.0.0.1 ${name}") (componentNames ++ resourceNames);
      }
    ]
    # HTTPS reverse proxy, in the `reverse-proxy` resource.
    ++ lib.optional app.services.reverseProxy.enable (
      lib.modules.importApply ../modules/reverse-proxy/nginx.nix { inherit app lib; }
    );
  };

  # The same module with trial enabled: default secrets and a self-signed
  # certificate.
  trialModule = {
    imports = [ nixosModule ];
    forge.apps.${app.name}.trial = true;
  };

  vm = forge-inputs.nixpkgs.lib.nixosSystem {
    inherit system;
    modules = [
      trialModule
      (lib.modules.importApply ./trial/general.nix args)
      (lib.modules.importApply ./trial/virt.nix args)
    ];
  };
in
{
  deployment = {
    inherit nixosModule;
  };

  trial = {
    # Used by the NixOS test.
    module = trialModule;

    # NixOS virtual machine which runs the app (`vm` output).
    vm = vm.config.system.build.vm;
  };
}
