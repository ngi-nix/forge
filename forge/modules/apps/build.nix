# Builds everything produced from an app configuration: container images, the
# NixOS module, the virtual machine and service tests.
#
# These results are kept out of the app configuration
# (`config.forge.apps.<name>`), which only describes the app.
#
# Runtimes are built for `trial` (trying the app, with insecure defaults) and,
# for NixOS, for `deployment`. Containers are built only for trial yet.
{
  lib,
  pkgs,
  forge-inputs,
  forge-lib,
  forgeConfig,
  system,
}@args:
app:
let
  runtimes = app.services.runtimes;

  container = {
    trial = import ./app/services/runtimes/container/results.nix (
      args
      // {
        inherit app;
        runtime = runtimes.container;
        trial = true;
      }
    );
  };

  nixos = import ./app/services/runtimes/nixos/results.nix (
    args
    // {
      inherit app;
      runtime = runtimes.nixos;
    }
  );

  testArgs = args // {
    inherit app container nixos;
    test = app.test.services;
  };
in
{
  inherit container nixos;

  tests = {
    container = import ./app/test/services/container.nix testArgs;
    nixos = import ./app/test/services/nixos.nix testArgs;
  };
}
