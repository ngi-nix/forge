{
  app,

  pkgs,
  lib,
  ...
}:
{ config, ... }:
let
  # Defined only if the reverse proxy is enabled.
  runtimeValues = app.services.runtimeValues {
    inherit (config.forge.apps.${app.name}.reverseProxy) domain;
    port = config.forge.apps.${app.name}.reverseProxy.publicPort;
  };

  replaceRuntimeValues = import ../../lib/replace-runtime-values.nix {
    inherit lib pkgs;
    values = runtimeValues;
  };

  parametersFile = "/etc/forge/${app.name}/parameters.env";

  toLine =
    name: parameter:
    "# ${name}="
    + lib.optionalString (parameter.value != null) (
      lib.escapeShellArg (replacePlaceholders (lib.generators.mkValueStringDefault { } parameter.value))
    );

  # A value can contain a placeholder of a runtime value.
  replacePlaceholders = lib.replaceStrings (map (name: "@${name}@") (lib.attrNames runtimeValues)) (
    lib.attrValues runtimeValues
  );

  parametersText = lib.concatLines (
    [
      "# Parameters of ${app.name}. Uncomment a line to change its value. Then restart the services:"
      "# systemctl restart ${toString (lib.attrNames app.services.components)}"
    ]
    ++ lib.mapAttrsToList toLine app.environmentParameters
  );

  escapeTmpfilesArgument = lib.replaceStrings [ "\\" "%" "\n" ] [ "\\\\" "%%" "\\n" ];

  # Components which run as their own user, created for them (see `process.user`).
  componentsWithUser = lib.filterAttrs (
    _: component: component.process.user != "prefer-dynamic"
  ) app.services.components;
in
{
  # Make the file only if it does not exist, to keep the changes of the user.
  systemd.tmpfiles.rules = lib.optionals (app.environmentParameters != { }) [
    "d ${dirOf parametersFile} 0755 root root -"
    "f ${parametersFile} 0644 root root - ${escapeTmpfilesArgument parametersText}"
  ];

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
      environment = service.process.environmentValues // {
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
          # The values in this file replace the values of `environment`.
          EnvironmentFile = "-${parametersFile}";
          PassEnvironment = lib.attrNames service.process.environmentValues;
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
