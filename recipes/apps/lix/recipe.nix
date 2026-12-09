{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.lix = {
    # TODO expose all of lixPackageSets, once https://github.com/ngi-nix/forge/issues/829 is solved
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.lixPackageSets.stable.lix;
    };
  };

  apps.lix = {
    displayName = "Lix";
    description = "A modern and fast implementation of the Nix package manager.";
    categories = with forge-lib.categories; [
      Development
    ];
    usage = ''
      Lix is a modern, delicious implementation of the Nix package manager, focused on correctness, usability, and growth – and committed to doing right by its community.

      **Note:** Prefer installing Lix following the official instructions at [https://lix.systems/install/](https://lix.systems/install/).
    '';

    icon = ./icon.svg;

    links = {
      website = "https://lix.systems";
      docs = "https://wiki.lix.systems/books";
      source = "https://git.lix.systems/lix-project/lix";
    };

    ngi.grants = {
      Commons = [ "RPC-framework" ];
    };

    programs = {
      mainPackage = pkgs.lix;
      packages = [ pkgs.lix ];
      runtimes.program.enable = true;
      runtimes.shell.enable = true;
    };

    test.programs.script = ''
      nix --version | grep "Lix"
    '';
  };
}
