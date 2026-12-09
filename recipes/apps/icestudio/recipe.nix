{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.icestudio = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.icestudio;
    };
  };

  apps.icestudio = {
    displayName = "Icestudio";
    description = "Visual developer tool for development of FPGAs.";
    categories = with forge-lib.categories; [ Electronics ];
    usage = ''
      Icestudio is a visual editor for open FPGA boards that lets you design
      digital circuits using a block-based graphical interface.
    '';

    icon = ./icon.svg;

    links = {
      website = "https://icestudio.io/";
      source = "https://github.com/FPGAwars/icestudio";
      docs = "https://github.com/FPGAwars/icestudio/wiki";
    };

    ngi.grants = {
      Entrust = [
        "Icestudio"
      ];
    };

    programs = {
      mainPackage = pkgs.icestudio;
      runtimes.program.enable = true;
    };

    test.programs.script = ''
      icestudio --version | grep "nwjs"
    '';
  };
}
