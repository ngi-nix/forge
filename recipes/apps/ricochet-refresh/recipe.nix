{
  pkgs,
  config,
  forge-lib,
  ...
}:
let
  app = config.apps.ricochet-refresh;
  usageSnippets = forge-lib.snippets.usage app;
in
{
  pkgs.ricochet-refresh = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.ricochet-refresh;
    };
  };

  apps.ricochet-refresh = {
    displayName = "Ricochet Refresh";
    description = "Secure chat without DNS or WebPKI.";
    categories = with forge-lib.categories; [
      Chat
      P2P
    ];
    longDescription = ''
      Ricochet Refresh is an instant messenger that establishes a direct,
      peer-to-peer connection between you and your contacts over the Tor
      network, without a central server and without revealing your identity or
      IP address to anyone you talk to.
    '';
    usage = ''
      First, ${usageSnippets.run-program}, to launch the Ricochet Refresh desktop application.

      Then you can connect to Tor directly or Configure your network.
      Once connected, share your Ricochet ID with others to communicate.

      Note that, security and anonymity are difficult, deep topics — evaluate your own
      risks and threats, and don't rely on Ricochet Refresh alone for safety.

      See the [Website](${app.links.website}) for more info and FAQs.
    '';

    icon = ./icon.svg;

    links = {
      website = "https://www.ricochetrefresh.net";
      docs = "https://github.com/blueprint-freespeech/ricochet-refresh#readme";
      source = "https://github.com/blueprint-freespeech/ricochet-refresh";
    };

    ngi.grants = {
      Commons = [
        "Rico-UX"
      ];
      Review = [
        "Rico"
      ];
    };

    programs = {
      mainPackage = pkgs.ricochet-refresh;
      packages = [ pkgs.ricochet-refresh ];
      runtimes.program.enable = true;
      runtimes.shell.enable = true;
    };

    # ricochet-refresh doesn't have any cli to test
  };
}
