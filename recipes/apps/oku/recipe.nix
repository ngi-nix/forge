{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.oku = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.oku;
    };
  };

  apps.oku = {
    displayName = "Oku";
    description = "Browser and encrypted data vault based on IPFS.";
    categories = with forge-lib.categories; [ WebBrowser ];
    usage = ''
      Oku is a web browser built on top of IPFS that provides an encrypted personal
      data vault and supports peer-to-peer websites.
    '';

    links = {
      docs = "https://github.com/okubrowser/oku#readme";
      source = "https://github.com/okubrowser/oku";
    };

    ngi.grants = {
      Entrust = [
        "Oku"
      ];
    };

    programs = {
      mainPackage = pkgs.oku;
      runtimes.program.enable = true;
    };
  };
}
