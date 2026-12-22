# OCI images of the enabled resources, each running a NixOS system with the
# configuration of its resource.
{
  runtime,
  trial,
  forge-inputs,
  forge-lib,
  forgeConfig,
  lib,
  pkgs,
  system,

  app,
  ...
}:
lib.mapAttrs (
  name: resource:
  let
    nixosEval = forge-inputs.nixpkgs.lib.nixosSystem {
      inherit system;
      modules = [
        (resource.nixosConfig)
        (runtime.resources.${name}.nixosConfig or { })
        (lib.optionalAttrs (name == "reverse-proxy") {
          imports = [
            (lib.modules.importApply ../modules/trial.nix { inherit app lib; })
            (lib.modules.importApply ../modules/reverse-proxy/nginx.nix { inherit app lib; })
          ];
          # Self-signed certificate in trial.
          forge.apps.${app.name}.trial = trial;
        })
        (pkgs.path + "/nixos/modules/profiles/minimal.nix")
        {
          boot.isContainer = true;
          boot.specialFileSystems = lib.mkForce { };
          boot.nixStoreMountOpts = lib.mkForce [ ];
          networking.hostName = "";
          networking.useDHCP = false;
          networking.resolvconf.enable = false;
          environment.etc.hosts.enable = false;
          systemd.services.systemd-logind.enable = false;
          systemd.services.console-getty.enable = false;
          systemd.sockets.nix-daemon.enable = lib.mkDefault false;
          systemd.services.nix-daemon.enable = lib.mkDefault false;
          systemd.oomd.enable = false;
          system.nssModules = lib.mkForce [ ];
          system.disableInstallerTools = true;
          system.switch.enable = false;
          services.nscd.enable = false;
          services.journald.settings.Journal.Storage = "volatile";
          system.activationScripts.logs-hint.text = ''
            echo "Run 'podman exec \$(podman ps -qf name=${app.name}_${name}) journalctl -f' to see more logs ..."
          '';

          nix.enable = false;
          system.stateVersion = forgeConfig.forge.nixosStateVersion;
        }
      ];
    };
    toplevel = nixosEval.config.system.build.toplevel;
    initScript = pkgs.runCommand "${name}-init" { } ''
      mkdir -p $out/usr/sbin
      ln -s ${toplevel}/init $out/usr/sbin/init
    '';
    tag = forge-lib.nixStoreHash initScript;
    stream = pkgs.dockerTools.streamLayeredImage {
      name = "${app.name}-${name}";
      inherit tag;
      contents = [ initScript ];
      config = {
        Cmd = [ "/usr/sbin/init" ];
        Env = [
          "container=docker"
          "PATH=/usr/bin:/run/current-system/sw/bin/"
        ];
        StopSignal = "SIGRTMIN+3";
        Labels = {
          ngi-forge = "true";
          "ngi-forge.type" = "resource";
        };
      };
    };
  in
  {
    inherit tag stream;
    copyToArchive = tar: "${stream} 2>/dev/null > ${tar}";
  }
) app.services.derived.enabledResources
