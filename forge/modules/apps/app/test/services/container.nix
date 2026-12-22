# NixOS test which runs the app services in containers
# (`test-services-container` output).
#
# `test` is the test configuration (`apps.<name>.test.services`).
# `container` is what the container runtime built
# (`../../services/runtimes/container/results.nix`); the test runs its
# `trial`.
{
  lib,

  app,
  test,
  container,
  forgeConfig,
  pkgs,
  ...
}:
let
  # Publish endpoints also on their original ports, to reach them on the
  # same ports as in the NixOS test.
  originalPorts =
    endpoints:
    map (
      endpoint:
      "${toString endpoint.port}:${toString endpoint.port}"
      + lib.optionalString (endpoint.protocol == "udp") "/udp"
    ) (lib.filter (endpoint: endpoint.forwardedPort != endpoint.port) endpoints);

  composeOverrideFile = pkgs.writeText "${app.name}-compose-test.yaml" (
    lib.generators.toYAML { } {
      services = lib.filterAttrs (_: service: service.ports != [ ]) (
        lib.mapAttrs (_: endpoints: {
          ports = originalPorts endpoints;
        }) app.services.derived.exposedEndpoints
      );
    }
  );
in
(pkgs.testers.runNixOSTest {
  name = "${app.name}-container-test";
  nodes.machine = lib.mkMerge [
    {
      virtualisation.podman.enable = true;
      virtualisation.containers.enable = true;
      # Images are stored twice: as archives and loaded in podman.
      virtualisation.diskSize = 8192;
      system.stateVersion = forgeConfig.forge.nixosStateVersion;
      environment.systemPackages = app.programs.packages ++ test.packages ++ [ pkgs.podman-compose ];
    }
    test.nixosConfig
  ];
  testScript = ''
    machine.start()
    machine.wait_for_unit("multi-user.target")
    machine.succeed("COMPOSE_OVERRIDE_FILE=${composeOverrideFile} ${lib.getExe container.trial.runContainer} --detach")
    machine.succeed("${pkgs.writeShellScript "${app.name}-container-test-script" ''
      set -euo pipefail
      export FORGE_RUNTIME=container
      ${test.script}
    ''}")
  '';
}).overrideTestDerivation
  (_: lib.optionalAttrs (!test.sandbox) { __noChroot = true; })
