{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.xrsh = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.xrsh;
    };
  };

  apps.xrsh = {
    displayName = "xrsh";
    description = "Interactive text/OS terminal inside WebXR.";
    categories = with forge-lib.categories; [ TerminalEmulator ];
    usage = ''
      xrsh is a terminal emulator and Linux ISO launcher that runs inside a WebXR
      environment, enabling REPLs and interactive sessions in virtual reality.

      Launch xrsh

      ```bash
      xrsh
      ```
    '';

    links = {
      website = "https://xrsh.isvery.ninja";
      docs = "https://forgejo.isvery.ninja/xrsh/xrsh";
      source = "https://forgejo.isvery.ninja/xrsh/xrsh";
    };

    ngi.grants = {
      Entrust = [
        "xrsh"
      ];
    };

    programs = {
      packages = [
        pkgs.xrsh
      ];

      runtimes.shell.enable = true;
    };

    test.programs = {
      packages = [ pkgs.curl ];
      script = ''
        xrsh &
        curl --retry 10 --retry-connrefused -fs localhost:8080 > /dev/null
        kill %1
      '';
    };
  };
}
