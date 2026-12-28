# Builds everything produced from an app configuration: shell bundle and
# program of the programs, container images, NixOS module, virtual machine,
# SBOM, and program and service tests.
#
# These results are kept out of the app configuration
# (`config.forge.apps.<name>`), which only describes the app.
#
# Runtimes are built for `trial` (trying the app, with insecure defaults) and,
# for NixOS, for `deployment`. Containers are built only for trial yet.
{
  lib,
  pkgs,
  bombon,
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

  # Software Bill of Materials (CycloneDX) of the app: its programs,
  # services and container. SBOM of a NixOS system with the app is made
  # by `forge-lib.deploy.sbom`.
  sbom = bombon.buildBom programs.shell {
    # The app packages are given, because bombon finds their metadata
    # only through `drvAttrs`, and not through the string context of
    # eg. a container image.
    extraPaths =
      app.packages.programs
      ++ app.packages.services
      ++ lib.optional runtimes.container.enable container.trial.runContainer;
  };
in
{
  inherit
    programs
    container
    nixos
    sbom
    ;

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
