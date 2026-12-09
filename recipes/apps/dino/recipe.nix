{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.dino = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.dino;
    };
  };

  apps.dino = {
    displayName = "Dino";
    description = "Open source XMPP messaging application.";
    categories = with forge-lib.categories; [ Chat ];
    usage = ''
      Dino is an open-source chat client desktop application, based on the XMPP protocol. It focuses on providing a clean and reliable Jabber/XMPP experience while having your privacy in mind.
    '';

    icon = ./icon.svg;

    links = {
      source = "https://github.com/dino/dino";
      website = "https://dino.im";
      docs = "https://github.com/dino/dino/wiki";
    };

    ngi.grants = {
      Commons = [ "Dino-UX" ];
      Review = [ "Dino" ];
    };

    programs = {
      mainPackage = pkgs.dino;
      runtimes.program.enable = true;
    };

    test.programs = {
      packages = [ pkgs.xvfb-run ];
      script = ''
        export HOME=$TMPDIR
        xvfb-run dino --version | grep "Dino"
      '';
    };
  };
}
