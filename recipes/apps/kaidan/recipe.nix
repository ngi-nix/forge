{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.kaidan = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.kaidan;
    };
  };

  apps.kaidan = {
    displayName = "Kaidan";
    description = "User-friendly and modern chat app, using XMPP.";
    categories = with forge-lib.categories; [ Chat ];
    usage = ''
      Kaidan is a user-friendly and modern chat app for every device.

      It uses the open communication protocol XMPP (Jabber).
      Unlike other chat apps, you are not dependent on one specific service provider.

      Kaidan does not have all basic features yet and has still some stability issues.
      Current features include audio messages, video messages, and file sharing.
    '';

    links = {
      website = "https://www.kaidan.im";
      docs = "https://invent.kde.org/network/kaidan";
      source = "https://invent.kde.org/network/kaidan";
    };

    ngi.grants = {
      Commons = [
        "Kaidan-MUC"
      ];
      Review = [
        "Kaidan"
        "Kaidan-Groups"
        "Kaidan-AV"
        "Kaidan-Mediasharing"
      ];
      Entrust = [
        "Kaidan-Auth"
      ];
    };

    programs = {
      mainPackage = pkgs.kaidan;
      packages = [ pkgs.kaidan ];
      runtimes.shell.enable = true;
      runtimes.program.enable = true;
    };

    test.programs.script = ''
      QT_QPA_PLATFORM=offscreen kaidan --version | grep "kaidan"
    '';
  };
}
