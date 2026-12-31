{
  config,
  forge-lib,
  pkgs,
  ...
}:

let
  app = config.apps.rosenpass;
  usageSnippets = forge-lib.snippets.usage app;
in

{
  pkgs.rosenpass = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.rosenpass;
    };
  };

  pkgs.rosenpass-tools = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.rosenpass-tools;
    };
  };

  apps.rosenpass = {
    displayName = "Rosenpass";
    description = "Build post-quantum-secure VPNs with WireGuard.";
    longDescription = ''
      Rosenpass is a formally verified, post-quantum-secure key exchange tool
      that enhances WireGuard by periodically exchanging post-quantum pre-shared
      keys over UDP while leaving data transport to WireGuard.
    '';
    categories = with forge-lib.categories; [
      Network
      Security
    ];
    icon = ./icon.svg;
    usage = ''
      First, ${usageSnippets.run-shell}.

      Generate a demo configuration and post-quantum keypair:

      ```bash
      rosenpass gen-config demo.toml
      rosenpass gen-keys demo.toml
      ```

      You can also use the `rp` wrapper helper for key management and peer
      exchange:

      ```bash
      rp genkey private-keys
      rp pubkey private-keys public-keys
      ```

      ${usageSnippets.see-docs}
    '';

    links = {
      docs = "https://rosenpass.eu/docs/";
      source = "https://github.com/rosenpass/rosenpass";
      website = "https://rosenpass.eu/";
    };

    ngi.grants = {
      Core = [
        "Rosenpass-integration"
      ];
      Review = [
        "Rosenpass"
        "Rosenpass-API"
      ];
    };

    programs = {
      mainPackage = pkgs.rosenpass;
      packages = [
        pkgs.rosenpass
        pkgs.rosenpass-tools
      ];
      runtimes.shell.enable = true;
    };

    test.programs.script = ''
      rosenpass --version | grep -q "${pkgs.rosenpass.version}"

      rosenpass gen-config demo.toml
      rosenpass gen-keys demo.toml
      test -s rp-public-key
      test -s rp-secret-key

      rp genkey private-keys
      rp pubkey private-keys public-keys
      test -s public-keys/pqpk
      test -s public-keys/wgpk
    '';
  };
}
