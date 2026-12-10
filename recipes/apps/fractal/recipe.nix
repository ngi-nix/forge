{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.fractal = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.fractal;
    };
  };

  apps.fractal = {
    displayName = "Fractal";
    description = "Native client for the Matrix protocol.";
    categories = with forge-lib.categories; [ Chat ];
    usage = ''
      Fractal is a Matrix messaging app for GNOME written in Rust. Its interface is optimized for collaboration in large groups, such as free software projects, and will fit all screens, big or small.

      See also [Security best practices](https://gitlab.gnome.org/World/fractal#security-best-practices).
    '';

    icon = ./icon.svg;

    links = {
      docs = "https://world.pages.gitlab.gnome.org/fractal";
      source = "https://gitlab.gnome.org/World/fractal";
    };

    ngi.grants = {
      Review = [ "Fractal" ];
    };

    programs = {
      mainPackage = pkgs.fractal;
      runtimes.program.enable = true;
    };

    test.programs = {
      packages = [ pkgs.xvfb-run ];
      script = ''
        xvfb-run fractal --version 2>&1 | grep "Version:"
      '';
    };
  };
}
