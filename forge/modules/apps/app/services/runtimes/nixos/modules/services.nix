{
  app,

  pkgs,
  lib,
  ...
}:
{ config, ... }:
let
  replaceRuntimeValues = import ../../lib/replaceRuntimeValues.nix {
    inherit lib pkgs;
    # Defined only if the reverse proxy is enabled.
    values = app.services.runtimeValues {
      inherit (config.forge.apps.${app.name}.reverseProxy) domain;
      port = config.forge.apps.${app.name}.reverseProxy.publicPort;
    };
  };

  # File with the parameters set at runtime (see `apps.<name>.runtimeParameters`).
  parametersFile = "/etc/forge/${app.name}/parameters.env";

  # Initial content of the file: the runtime parameters with their default
  # values, commented out. Escaped for the argument of tmpfiles.d, which
  # expands `%` specifiers and backslash escapes. Each line ends with a newline,
  # so that lines can be appended to the file.
  parametersFileText = lib.concatMapStrings (line: line + "\n") (
    [
      "# Runtime parameters of ${app.name}. Uncomment and change them, then restart"
      "# the services of the app (systemctl restart ${lib.concatStringsSep " " (lib.attrNames app.services.components)})."
    ]
    ++ lib.mapAttrsToList (
      name: value: "# ${name}=${lib.escapeShellArg value}"
    ) app.parameterEnvironment
  );
  escapeTmpfilesArgument = lib.replaceStrings [ "\\" "%" "\n" ] [ "\\\\" "%%" "\\n" ];
in
{
  # Created only if it is missing, so the changes of the users are kept.
  # `/etc/forge` is created with the directory of the app (a line for it in each
  # app would be a duplicate line for systemd-tmpfiles).
  systemd.tmpfiles.rules = lib.optionals (app.parameterEnvironment != { }) [
    "d /etc/forge/${app.name} 0755 root root -"
    "f ${parametersFile} 0644 root root - ${escapeTmpfilesArgument parametersFileText}"
  ];

  users.groups = lib.mkMerge (
    lib.mapAttrsToList (serviceName: _: { ${serviceName} = { }; }) (
      lib.filterAttrs (_: service: service.process.user != "prefer-dynamic") app.services.components
    )
  );

  users.users = lib.mkMerge (
    lib.mapAttrsToList (serviceName: _: {
      ${serviceName} = {
        isSystemUser = true;
        group = serviceName;
      };
    }) (lib.filterAttrs (_: service: service.process.user != "prefer-dynamic") app.services.components)
  );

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
            import ../../lib/mkServiceRunner.nix {
              inherit lib pkgs service;
              name = "${app.name}-${serviceName}";
              parameters = app.parameterEnvironment;
            }
          );
          # Parameters set at runtime (see `apps.<name>.runtimeParameters`).
          # The `-` prefix makes the file optional.
          EnvironmentFile = "-${parametersFile}";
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
                name = name;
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
