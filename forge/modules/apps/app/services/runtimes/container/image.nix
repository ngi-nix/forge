# Arguments of `dockerTools.streamLayeredImage` for a service component.
{
  app,

  service,
  serviceName,
  runner,
  runtimeConfig ? {
    packages = [ ];
  },
  forge-lib,
  pkgs,
  lib,
  ...
}:
let
  # Runtime parameters of the app, by environment variable (see
  # `apps.<name>.runtimeParameters`), for the users of the image.
  runtimeParameters = lib.listToAttrs (
    map (
      name:
      let
        variable = forge-lib.parameterEnvName name;
      in
      lib.nameValuePair variable {
        parameter = name;
        description = app.parameterDescriptions.${name};
        default = app.parameterEnvironment.${variable};
      }
    ) (lib.attrNames app.runtimeParameters)
  );

  # How to run the image without compose (see `container.load`), with the
  # `tmpfs` mounts and the published ports of compose.
  usage =
    let
      ports = map (
        endpoint:
        "-p ${toString endpoint.forwardedPort}:${toString endpoint.port}"
        + lib.optionalString (endpoint.protocol == "udp") "/udp"
      ) (lib.attrValues service.endpoints);

      command = lib.concatStringsSep " " (
        [ "podman run --tmpfs /tmp --tmpfs /run" ]
        ++ ports
        ++ lib.optional (runtimeParameters != { }) "[-e FORGE_PARAMETER_<NAME>=value ...]"
        ++ [ "localhost/${app.name}-${serviceName}:latest" ]
      );

      describeParameter =
        variable: parameter: "  ${variable}: ${parameter.description} Default: ${parameter.default}";
    in
    lib.concatStringsSep "\n" (
      [ command ]
      ++ lib.optionals (runtimeParameters != { }) (
        [
          ""
          "Runtime parameters:"
        ]
        ++ lib.mapAttrsToList describeParameter runtimeParameters
      )
    );
in
{
  name = "${app.name}-${serviceName}";

  contents =
    let
      uid = "1001";
      gid = "1001";
      etcFiles = pkgs.runCommand "etc-${serviceName}" { } ''
        mkdir -p $out/etc
        echo 'root:x:0:0:root:/root:/bin/sh' > $out/etc/passwd
        echo '${serviceName}:x:${uid}:${gid}:${serviceName}:${service.process.stateDir}:/sbin/nologin' >> $out/etc/passwd
        echo 'root:x:0:' > $out/etc/group
        echo '${serviceName}:x:${gid}:' >> $out/etc/group
        echo 'root:!:0::::::' > $out/etc/shadow
        echo '${serviceName}:!:1::::::' >> $out/etc/shadow
        echo 'hosts: files dns' > $out/etc/nsswitch.conf
      '';
    in
    [
      (pkgs.buildEnv {
        name = "runtime-bins";
        paths = [
          etcFiles
        ]
        ++ service.process.packages
        ++ runtimeConfig.packages
        ++ service.healthcheck.packages;
        pathsToLink = [
          "/bin"
          "/etc"
        ];
      })
      # Many scripts use `#!/usr/bin/env` in the shebang.
      pkgs.dockerTools.usrBinEnv
    ];

  config = {
    Entrypoint = [ (lib.getExe runner) ];
    WorkingDir = service.process.stateDir;
    User = if service.process.user == "root" then "root" else serviceName;
    Volumes = {
      "${service.process.stateDir}" = { };
    };
    Env =
      let
        envAttrsToList = attrs: lib.mapAttrsToList (n: v: "${n}=${v}") attrs;
      in
      envAttrsToList service.process.environment;
    Labels = {
      ngi-forge = "true";
      "ngi-forge.type" = "component";
      # Conventional label, shown by `podman image inspect`.
      inherit usage;
    }
    // lib.optionalAttrs (runtimeParameters != { }) {
      "ngi-forge.parameters" = builtins.toJSON runtimeParameters;
    }
    # https://github.com/opencontainers/image-spec/blob/main/annotations.md
    // lib.filterAttrs (_: value: value != null && value != "") {
      "org.opencontainers.image.title" = app.displayName;
      "org.opencontainers.image.description" = app.description;
      "org.opencontainers.image.url" = app.links.website;
      "org.opencontainers.image.source" = app.links.source;
      "org.opencontainers.image.documentation" = app.links.docs;
    };
  };
}
