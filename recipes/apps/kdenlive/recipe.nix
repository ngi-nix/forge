{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.kdenlive = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.kdePackages.kdenlive;
    };
  };

  apps.kdenlive = {
    displayName = "Kdenlive";
    description = "Free and open source video editor, based on MLT Framework and KDE Frameworks.";
    categories = with forge-lib.categories; [ Video ];
    usage = ''
      Kdenlive is a powerful, free and open-source video editor that brings professional-grade video editing capabilities to everyone. Whether you're creating a simple family video or working on a complex project, Kdenlive provides the tools you need to bring your vision to life.

      For more information about Kdenlive's features, tutorials, and community, please visit the [official website](https://kdenlive.org).
    '';

    icon = ./icon.svg;

    links = {
      website = "https://kdenlive.org";
      docs = "https://docs.kdenlive.org/en/index.html";
      source = "https://invent.kde.org/multimedia/kdenlive";
    };

    ngi.grants = {
      Commons = [ "Kdenlive" ];
    };

    programs = {
      mainPackage = pkgs.kdenlive;
      runtimes.program.enable = true;
    };

    test.programs.script = ''
      QT_QPA_PLATFORM=offscreen kdenlive --version | grep "kdenlive"
    '';
  };
}
