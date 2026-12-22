# Builds everything produced from an app configuration: shell bundle and
# program of the programs, container images, NixOS module, virtual machine,
# and program and service tests.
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

  programs = {
    # Packages of the shell runtime, in one package (the app package).
    shell = pkgs.symlinkJoin {
      name = app.name;
      paths = app.programs.packages;
    };
    # Package launched by the program runtime.
    program = app.programs.mainPackage;
  };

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
  inherit programs container nixos;

  tests = {
    programs = import ./app/test/programs/program.nix (
      args
      // {
        inherit app programs;
        test = app.test.programs;
      }
    );
    container = import ./app/test/services/container.nix testArgs;
    nixos = import ./app/test/services/nixos.nix testArgs;
  };
}
