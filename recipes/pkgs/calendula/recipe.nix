{
  lib,
  pkgs,
  ...
}:

{
  pkgs.calendula = {
    version = "1.0.0";
    description = "CLI to manage calendars supporting CalDAV and ICS.";
    homePage = "https://pimalaya.org";
    mainProgram = "calendula";
    license = lib.licenses.agpl3Plus;

    source = {
      git = "github:pimalaya/calendula/v1.0.0";
      hash = "sha256-3ptUdsSEuYOIijAP7OT1flNcxxCsxNmMghGIlvwFDPA=";
    };

    build.builders.rust = {
      enable = true;
      cargoHash = "sha256-yBW49RVB6CGQz3wHazNEMQDsBtXD8+dNe0NnHHrmm7c=";
      packages.run = with pkgs; [
        libgit2
        sqlite
      ];
      packages.build = with pkgs; [ pkg-config ];
    };

    # Same pimalaya codebase pattern as cardamum — doc comments contain shell
    # and iCalendar examples not marked `ignore`, causing doctest failures.
    build.extraAttrs = {
      cargoTestFlags = [
        "--bins"
      ];
    };

    test.script = ''
      calendula --version
      calendula --help
    '';
  };
}
