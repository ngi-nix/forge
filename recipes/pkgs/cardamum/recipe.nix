{
  lib,
  pkgs,
  ...
}:

{
  pkgs.cardamum = {
    version = "1.0.0";
    description = "CLI to manage contacts supporting CardDAV and Vdir.";
    homePage = "https://pimalaya.org";
    mainProgram = "cardamum";
    license = lib.licenses.agpl3Plus;

    source = {
      git = "github:pimalaya/cardamum/v1.0.0";
      hash = "sha256-e3pDzIFJbx1dDCF3lQjhPJ1cp+7TxlXWZQdpsFE/XVI=";
    };

    build.builders.rust = {
      enable = true;
      cargoHash = "sha256-19oaNxulVrW6HpdcTHh3YtBPz0FKDkrk3W99F5hWMjU=";
      packages.run = with pkgs; [
        libgit2
        sqlite
      ];
      packages.build = with pkgs; [ pkg-config ];
    };

    # Upstream lib.rs has shell/VCard examples in doc comments not marked
    # `ignore`, causing doctest compilation failures. Unit tests pass fine.
    build.extraAttrs = {
      cargoTestFlags = [
        "--bins"
      ];
    };

    test.script = ''
      cardamum --version
      cardamum --help
    '';
  };
}
