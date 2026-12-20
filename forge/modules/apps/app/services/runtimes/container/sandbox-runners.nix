# Runners of the service components on the host, without containers, each in a
# bubblewrap sandbox.
{
  config,
  lib,
  pkgs,

  componentsWithRuntimeValues,
  runners,
  ...
}:
lib.mapAttrs (
  serviceName: service:
  let
    inherit (service.process) stateDir;
    componentPackages = service.process.packages;
    runtimeComponentPackages = config.components.${serviceName}.packages or [ ];
    binPaths = lib.makeBinPath ([ pkgs.coreutils ] ++ componentPackages ++ runtimeComponentPackages);
    environment = service.process.environmentValues // {
      PATH = binPaths;
    };
    runner = runners.${serviceName};
    flags = [
      # Give the service only the environment of the component.
      "--clearenv"
    ]
    ++ lib.concatLists (
      lib.mapAttrsToList (name: value: [
        "--setenv"
        name
        value
      ]) environment
    )
    # Hide the files of the host. Each directory is an empty `tmpfs`.
    ++
      lib.concatMap
        (path: [
          "--tmpfs"
          path
        ])
        [
          "/nix"
          "/tmp"
          "/run"
          "/var"
          "/etc"
        ]
    ++ [
      # Make new `/dev` and `/proc` file systems for the sandbox.
      "--dev"
      "/dev"
      "--proc"
      "/proc"
      # Give read-only access to the store paths and to `/sys`.
      "--ro-bind"
      "/nix/store"
      "/nix/store"
      "--ro-bind"
      "/sys"
      "/sys"
      # Name resolution of the host. Skipped if the file does not exist.
      "--ro-bind-try"
      "/etc/resolv.conf"
      "/etc/resolv.conf"
      # Isolate the processes, the host name, the IPC objects and the
      # cgroups from the host. The network stays shared, thus the service
      # is available on the ports of the host.
      "--unshare-pid"
      "--unshare-uts"
      "--unshare-ipc"
      "--unshare-cgroup"
      # Stop the sandbox when the calling process stops.
      "--die-with-parent"
      # Make the state directory and start the service in it.
      "--dir"
      stateDir
      "--chdir"
      stateDir
    ];
  in
  pkgs.writeShellApplication {
    name = "${runner.name}-sandbox";
    runtimeInputs = [ pkgs.bubblewrap ];
    text = ''
      exec bwrap \
        ${lib.escapeShellArgs flags} \
        -- ${lib.getExe runner} "$@"
    '';
    meta.badPlatforms = lib.platforms.darwin; # bubblewrap is not available on macOS
  }
) componentsWithRuntimeValues
