{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.comaps = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.comaps;
    };
  };

  apps.comaps = {
    displayName = "CoMaps";
    description = "A community-led fork of Organic Maps focused on free and open navigation with privacy.";
    categories = with forge-lib.categories; [
      Geography
      Network
    ];
    usage = ''
      CoMaps is a navigation app focused on speed, privacy, battery efficiency and minimization of network utilization.
      It uses offline maps that enable navigation in places far from civilization or in cities with complex traffic networks.

      To learn more about what CoMaps does best, see [here](https://www.comaps.app/support/what-does-comaps-do-best/) and to see CoMaps sources of data, see [here](https://www.comaps.app/support/which-data-sources-does-comaps-use/).
      More general suport can be found [here](https://www.comaps.app/support/).
    '';

    icon = ./icon.svg;

    links = {
      website = "https://www.comaps.app/";
      docs = "https://www.comaps.app/support/";
      source = "https://codeberg.org/comaps/comaps";
    };

    ngi.grants = {
      Commons = [
        "CoMaps"
      ];
    };

    programs = {
      mainPackage = pkgs.comaps;
      runtimes.program.enable = true;
    };

    test.programs.script = ''
      export HOME=$(mktemp -d)
      CoMaps -version | grep "CoMaps"
    '';
  };
}
