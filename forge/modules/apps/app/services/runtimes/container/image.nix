# Arguments of `dockerTools.streamLayeredImage` for a service component.
{
  app,

  service,
  serviceName,
  runner,
  runtimeConfig ? {
    packages = [ ];
  },
  pkgs,
  lib,
  ...
}:
let
  # Directory of the secret files of the component, where they are generated on
  # the first start if `CREDENTIALS_DIRECTORY` is set to it (see `container.nix`).
  secretsDir = "/var/lib/forge/secrets/${app.name}/${serviceName}";

  # Endpoints of the component served by the HTTPS reverse proxy, by name.
  proxiedEndpoints = lib.filterAttrs (_: endpoint: endpoint.proxy.path != null) service.endpoints;

  # How to run the image without compose (see `container.load`), with the
  # `tmpfs` mounts of compose, and the parameters and secrets of the app. All
  # endpoints are published, also the proxied ones, which compose does not
  # publish, because there is no reverse proxy without compose.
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
        ++ [ "localhost/${app.name}-${serviceName}:latest" ]
      );

      section =
        title: lines:
        lib.optionals (lines != [ ]) (
          [
            ""
            title
          ]
          ++ lines
        );

      # `toString true` would be "1".
      valueToText = value: if lib.isBool value then lib.boolToString value else toString value;

      describeParameter =
        name: value: "  ${name}: ${app.parameterDescriptions.${name}} Value: ${valueToText value}";

      # A secret is a file named after it, read from `CREDENTIALS_DIRECTORY` (the
      # runner sets `secret.environment` from the file, not from the environment
      # of the container).
      describeSecret = name: secret: "  ${name}: ${secret.description}";
    in
    lib.concatStringsSep "\n" (
      [ command ]
      ++ section "Endpoints of the HTTPS reverse proxy:" (
        lib.mapAttrsToList (
          name: endpoint: "  ${name}: port ${toString endpoint.port}, path ${endpoint.proxy.path}"
        ) proxiedEndpoints
        ++ lib.optionals (proxiedEndpoints != { }) [
          ""
          "  Without compose, these endpoints are reached directly, not through the"
          "  reverse proxy, thus the app might not fully work (eg. if it uses its"
          "  public HTTPS URL). To run the whole app with the reverse proxy:"
          "  nix run .#apps.${app.name}.container"
        ]
      )
      ++ section "Parameters (changed with a rebuild):" (
        lib.mapAttrsToList describeParameter app.parameters
      )
      ++ section "Secrets (files in CREDENTIALS_DIRECTORY):" (
        lib.mapAttrsToList describeSecret service.secrets
        ++ lib.optionals (service.secrets != { }) [
          ""
          "  Without CREDENTIALS_DIRECTORY, insecure default secrets are used, for"
          "  evaluation only. To generate the secrets on the first start, or to use"
          "  own secret files, set it to a directory in a volume:"
          "  -e CREDENTIALS_DIRECTORY=${secretsDir} -v ${app.name}-${serviceName}-secrets:${secretsDir}"
        ]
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
    };
  };
}
