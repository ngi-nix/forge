# Compose file which runs the containers of the service components and of the
# enabled resources.
{
  config,
  lib,
  pkgs,

  app,
  componentsWithSecrets,
  imageName,
  secretsDir,
  ...
}:
let
  enabledResources = app.services.result.enabledResources;

  componentNames = lib.attrNames app.services.components;

  resourceNames = lib.attrNames enabledResources;

  resourceNamesByRole =
    role: lib.attrNames (lib.filterAttrs (_: resource: resource.role == role) enabledResources);

  # Forward endpoints to the host, in compose `HOST:CONTAINER[/udp]` format.
  forwardedPorts =
    name:
    map (
      endpoint:
      "${toString endpoint.forwardedPort}:${toString endpoint.port}"
      + lib.optionalString (endpoint.protocol == "udp") "/udp"
    ) app.services.result.exposedEndpoints.${name};

  dependsOnCondition =
    depName:
    # Resources always have a health check.
    if enabledResources ? ${depName} || app.services.components.${depName}.healthcheck.enable then
      "service_healthy"
    else
      "service_started";

  componentServices = lib.mapAttrs (
    name: service:
    let
      environment =
        lib.optional (
          service.secrets != { } && !config.useDefaultSecrets
        ) "CREDENTIALS_DIRECTORY=${secretsDir name}"
        ++ lib.attrNames service.process.publicEnvironment;
    in
    {
      image = "localhost/${imageName name}:${config.result.images.${name}.tag}";
      ports = forwardedPorts name;
      # Backend resources start before components, components depend on them.
      depends_on = lib.genAttrs (service.dependsOn ++ resourceNamesByRole "backend") (depName: {
        condition = dependsOnCondition depName;
      });
      tmpfs = [
        "/tmp:rw,size=64m"
        "/run:rw,size=64m"
      ];
      volumes = [
        "${name}-data:${service.process.stateDir}"
      ]
      # Volume for generated secrets. Used only if `CREDENTIALS_DIRECTORY`
      # is set to it, otherwise default secrets are used.
      ++ lib.optional (service.secrets != { }) "${name}-secrets:${secretsDir name}";
      labels = [ "ngi-forge.type=component" ];
    }
    # A name without a value gives the container the variable of the host
    # if it is set. If not, the value of the image stays.
    // lib.optionalAttrs (environment != [ ]) { inherit environment; }
    // lib.optionalAttrs service.healthcheck.enable {
      healthcheck = {
        test = [ "CMD" ] ++ service.healthcheck.test;
        interval = service.healthcheck.interval;
        timeout = service.healthcheck.timeout;
        start_period = service.healthcheck.startPeriod;
        retries = service.healthcheck.retries;
      };
    }
  ) app.services.components;

  resourceDefaultHealthcheck = {
    test = [
      # Check for system reaching multi-user target and make sure that no
      # unit is failing
      "CMD-SHELL"
      ''
        if systemctl is-active --quiet multi-user.target \
          && [ "$(systemctl list-units --state failed --output json)" = "[]" ]; then
          logger "Healthcheck: OK"
          exit 0
        else
          logger "Healthcheck: FAILED"
          exit 1
        fi
      ''
    ];
    interval = "5s";
    timeout = "5s";
    start_period = "30s";
    retries = 10;
  };

  resourceServices = lib.mapAttrs (name: resource: {
    image = "localhost/${imageName name}:${config.result.images.${name}.tag}";
    ports = forwardedPorts name;
    # Frontend resources start after all components so that upstream
    # hostnames are registered in the container network DNS before the
    # resource process (e.g. nginx) performs its startup checks.
    depends_on = lib.optionalAttrs (resource.role == "frontend") (
      lib.genAttrs componentNames (depName: {
        condition = dependsOnCondition depName;
      })
    );
    tmpfs = [
      "/run"
      "/run/wrappers"
    ];
    volumes = [ "${name}-data:/var/lib" ];
    cap_add = [ "SYS_ADMIN" ];
    stop_signal = "SIGRTMIN+3";
    stop_grace_period = "30s";
    labels = [ "ngi-forge.type=resource" ];
    healthcheck = resourceDefaultHealthcheck;
  }) enabledResources;
in
pkgs.writeText "${app.name}-compose.yaml" (
  lib.generators.toYAML { } {
    services = lib.foldl lib.recursiveUpdate { } [
      resourceServices
      componentServices
    ];
    volumes =
      lib.genAttrs' (componentNames ++ resourceNames) (name: lib.nameValuePair "${name}-data" { })
      // lib.genAttrs' (lib.attrNames componentsWithSecrets) (
        name: lib.nameValuePair "${name}-secrets" { }
      );
  }
)
