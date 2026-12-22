# NixOS module part of the app: a systemd service of each service component.
{
  app,

  pkgs,
  lib,
  ...
}:
{ config, ... }:
let
  replaceRuntimeValues = import ../../lib/replace-runtime-values.nix {
    inherit lib pkgs app;
    # Defined only if the reverse proxy is enabled.
    inherit (config.forge.apps.${app.name}.reverseProxy) domain;
    port = config.forge.apps.${app.name}.reverseProxy.publicPort;
  };

  # Components which run as their own user, created for them (see `process.user`).
  componentsWithUser = lib.filterAttrs (
    _: component: component.process.user != "prefer-dynamic"
  ) app.services.components;
in
{
  users.groups = lib.mapAttrs (_: _: { }) componentsWithUser;

  users.users = lib.mapAttrs (serviceName: _: {
    isSystemUser = true;
    group = serviceName;
  }) componentsWithUser;

  systemd.services = lib.mapAttrs (
    serviceName: component:
    let
      service = replaceRuntimeValues component;

      requiredServiceUnits = map (a: a + ".service") (
        lib.filter (a: app.services.components ? ${a}) service.dependsOn
      );

      runtimeDirectory = "forge/${serviceName}";
    in
    {
      description = "${app.name}: ${serviceName}";
      wantedBy = [ "default.target" ];
      environment = service.process.environment // {
        XDG_CONFIG_HOME = "/run/${runtimeDirectory}";
      };
      path = service.process.packages;
      startLimitIntervalSec = 0;
      serviceConfig = lib.mkMerge [
        {
          Type = "simple";
          ExecStart = lib.getExe (
            import ../../lib/mk-service-runner.nix {
              inherit lib pkgs service;
              name = "${app.name}-${serviceName}";
            }
          );
          Restart = "always";
          RestartSec = "1";
          RuntimeDirectory = runtimeDirectory;
          PassEnvironment = lib.attrNames service.process.environment;
          User = lib.mkDefault serviceName;
          Group = lib.mkDefault serviceName;
          StateDirectory = lib.removePrefix "/var/lib/" service.process.stateDir;
          WorkingDirectory = service.process.stateDir;
        }
        (lib.optionalAttrs (service.process.user == "prefer-dynamic") {
          DynamicUser = true;
        })
        (lib.optionalAttrs (service.process.user == "root") {
          User = "root";
        })
        (lib.optionalAttrs service.healthcheck.enable {
          ExecStartPost =
            let
              hc = service.healthcheck;
              name = "${serviceName}-healthcheck";
            in
            lib.getExe (
              pkgs.writeShellApplication {
                inherit name;
                runtimeInputs = [ pkgs.coreutils ] ++ hc.packages;
                text = ''
                  sleep ${hc.startPeriod}
                  for _ in $(seq 1 ${toString hc.retries}); do
                    if timeout ${hc.timeout} ${lib.escapeShellArgs hc.test}; then
                      exit 0
                    fi
                    sleep ${hc.interval}
                  done
                  exit 1
                '';
              }
            );
          TimeoutStartSec = "infinity";
        })
      ];
      after = [ "default.target" ] ++ requiredServiceUnits;
      requires = requiredServiceUnits;
    }
  ) app.services.components;
}
