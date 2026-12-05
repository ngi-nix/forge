# Arguments of `dockerTools.streamLayeredImage` for a service component.
{
  app,

  service,
  serviceName,
  # See `imageName` in `../default.nix`.
  imageName,
  runner,
  runtimeConfig ? {
    packages = [ ];
  },
  pkgs,
  lib,
  ...
}:
let
  configFiles = map (file: { inherit (file) path format; }) (
    lib.filter (file: file.enable) (lib.attrValues service.process.configData)
  );

  references = lib.filterAttrs (_: link: link != null) service.process.references;

  # The subcommands of `process.usageSpec` at the start of `argv`, for example
  # `[ "server" ]`.
  helpCommand =
    command: argv:
    if argv != [ ] && command.subcommands or { } ? ${lib.head argv} then
      [ (lib.head argv) ] ++ helpCommand command.subcommands.${lib.head argv} (lib.tail argv)
    else
      [ ];
in
{
  name = imageName;

  # Compose mounts these as `tmpfs`. They must also exist in the image, so that
  # the image can start without compose, for example with `podman run`.
  extraCommands = ''
    mkdir --mode=1777 tmp run
  '';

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
    # The runner uses `process.argv` if the container gets no arguments. `Cmd`
    # cannot hold `process.argv`, because `Cmd` does not expand variables.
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
      envAttrsToList service.process.environmentValues;
    Labels = {
      ngi-forge = "true";
      "ngi-forge.type" = "component";
    }
    // lib.optionalAttrs (service.process.publicEnvironment != { }) {
      "ngi-forge.environment" = builtins.toJSON service.process.publicEnvironmentSchema;
    }
    // lib.optionalAttrs (configFiles != [ ]) {
      "ngi-forge.config-files" = builtins.toJSON configFiles;
    }
    // lib.optionalAttrs (service.process.publicConfig != { }) {
      "ngi-forge.config" = builtins.toJSON service.process.publicConfig;
    }
    // lib.optionalAttrs (service.process.usageSpec != null) {
      "ngi-forge.usage" = builtins.toJSON service.process.usageSpec;
    }
    // lib.optionalAttrs (references != { }) {
      "ngi-forge.references" = builtins.toJSON references;
    }
    # Conventional labels that show how to run the image:
    # `podman image inspect` and `skopeo inspect` show `usage`, and
    # `podman container runlabel help <image>` runs the command in `help`.
    // {
      usage = "podman run [-e NAME=value ...] [-v FILE:/config/PATH ...] IMAGE [argument ...]\n\n${runner.help}";
      help = lib.concatStringsSep " " (
        [ "podman run --rm IMAGE" ]
        ++ lib.optionals (service.process.usageSpec != null) (
          helpCommand service.process.usageSpec.cmd service.process.argv
        )
        ++ [ "--help" ]
      );
    }
    // lib.filterAttrs (_: value: value != null) {
      "org.opencontainers.image.title" = app.displayName;
      "org.opencontainers.image.description" = if app.description == "" then null else app.description;
      "org.opencontainers.image.url" = app.links.website;
      "org.opencontainers.image.source" = app.links.source;
      "org.opencontainers.image.documentation" = app.links.docs;
    };
  };
}
