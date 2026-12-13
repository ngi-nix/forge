{
  forge-lib,
  lib,
  pkgs,
  ...
}:
{
  pkgs.parula = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.parula;
    };
  };

  apps.parula = {
    displayName = "Parula";
    description = "Full-featured desktop email, chat, video conference, calendar and contacts client.";
    categories = with forge-lib.categories; [ Chat ];
    usage = ''
      Parula is a full desktop client combining email, chat,
      video conferencing, calendar, contacts, and file sharing in one app. Data
      is stored and processed locally rather than passing through a server or
      cloud service, apart from the mail/calendar/contacts servers you connect
      to (IMAP, JMAP, CalDAV, CardDAV, EWS, and others).

      On first launch, add an account (mail, calendar, or contacts) to get
      started; autoconfiguration is supported for common providers.
    '';

    links = {
      website = "https://parula.app";
      source = "https://github.com/parula-app/parula";
      docs = "https://github.com/parula-app/parula/wiki";
    };

    icon = ./icon.svg;

    ngi.grants = {
      Commons = [
        "Mustang-UI"
        "Mustang-UX"
      ];
    };

    programs = {
      mainPackage = pkgs.parula;
      packages = [ pkgs.parula ];
      runtimes.program.enable = true;
      runtimes.shell.enable = true;
    };
  };
}
