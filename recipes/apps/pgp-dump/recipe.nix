{
  config,
  forge-lib,
  pkgs,
  ...
}:

let
  app = config.apps.pgp-dump;
  usageSnippets = forge-lib.snippets.usage app;
in
{
  pkgs.pgp-dump = {
    build.builders.identity = {
      enable = true;
      # TODO remove once https://github.com/NixOS/nixpkgs/pull/609334 is available
      derivation = pkgs.callPackage ../../_nixpkgs/pgp-dump/package.nix { };
    };
  };

  apps.pgp-dump = {
    displayName = "pgp-dump";
    description = "Inspect OpenPGP data, packet by packet and byte by byte.";
    longDescription = ''
      pgp-dump is a CLI tool and browser-based WebAssembly inspector built on
      rPGP that examines OpenPGP keys, signatures, and encrypted messages packet
      by packet and byte by byte, with support for OpenPGP v6 and post-quantum
      cryptography.
    '';
    categories = with forge-lib.categories; [
      BinaryAnalysis
      Security
    ];
    icon = ./icon.svg;
    usage = ''
      #### Command-line tool

      First, ${usageSnippets.run-shell}.

      Save the sample public key as `${app.data."key.asc".name}`:

      ```text file ${app.data."key.asc".name}
      ${app.data."key.asc"}
      ```

      Inspect an OpenPGP file (ASCII-armored or binary):

      ```bash
      pgp-dump ${app.data."key.asc".name}
      ```

      Output every byte as structured JSON (via `pgp-json`):

      ```bash
      pgp-dump --json ${app.data."key.asc".name}
      ```

      Or browse packets interactively in the terminal:

      ```bash
      pgp-dump --interactive ${app.data."key.asc".name}
      ```

      #### Web interface (`pgp-dump-web`)

      To run the offline WebAssembly inspector in your browser, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      Then open
      [http://localhost:${toString app.services.components.pgp-dump-web.endpoints.web.forwardedPort}](http://localhost:${toString app.services.components.pgp-dump-web.endpoints.web.forwardedPort}).

      ${usageSnippets.see-docs}
    '';

    links = {
      docs = "https://github.com/rpgp/cli/blob/main/pgp-dump/README.md";
      source = "https://github.com/rpgp/cli";
      website = "https://rpgp.github.io/cli/";
    };

    ngi.grants = {
      Core = [
        "rPGP-cryptorefresh"
      ];
    };

    data = {
      "key.asc" = ''
        -----BEGIN PGP PUBLIC KEY BLOCK-----

        mDMEXEcE6RYJKwYBBAHaRw8BAQdArjWwk3FAqyiFbFBKT4TzXcVBqPTB3gmzlC/U
        b7O1u120F2FsaWNlQGF1dG9jcnlwdC5leGFtcGxliJYEExYIAD4WIQTrhbtfozp1
        4V6UTmPyMVUMT0fjjgUCXEcE6QIbAwUJA8JnAAULCQgHAgYVCgkICwIEFgIDAQIe
        AQIXgAAKCRDyMVUMT0fjjkqLAP9frlijwBJvA+HFnqCZcYIVxlyXzS5Gi5gMTpp3
        7K73jgD/VbKYhkwk9iu689OYH4K7q7LbmdeaJ+RX88Y/ad9hZwy4OARcRwTpEgor
        BgEEAZdVAQUBAQdAQv8GIa2rSTzgqbXCpDDYMiKRVitCsy203x3sE9+eviIDAQgH
        iHgEGBYIACAWIQTrhbtfozp14V6UTmPyMVUMT0fjjgUCXEcE6QIbDAAKCRDyMVUM
        T0fjjlnQAQDFHUs6TIcxrNTtEZFjUFm1M0PJ1Dng/cDW4xN80fsn0QEA22Kr7VkC
        jeAEC08VSTeV+QFsmz55/lntWkwYWhmvOgE=
        =mZAd
        -----END PGP PUBLIC KEY BLOCK-----
      '';
    };

    programs = {
      mainPackage = pkgs.pgp-dump;
      packages = [
        pkgs.pgp-dump
      ];
      runtimes.shell.enable = true;
    };

    parameters = {
      port = {
        value = 8080;
        description = "Port of the pgp-dump web interface.";
      };
    };

    services = {
      components.pgp-dump-web = {
        process.environment = {
          PGP_DUMP_WEB_ROOT = "${pkgs.pgp-dump-web}/share/pgp-dump-web";
        };
        process.configData."Caddyfile" = {
          source = ./Caddyfile;
          path = "Caddyfile";
          parameters = [ "port" ];
        };
        process.command = pkgs.caddy;
        process.argv = [
          "run"
          "--adapter"
          "caddyfile"
          "--config"
          "$XDG_CONFIG_HOME/Caddyfile"
        ];
        endpoints = {
          web = {
            port = app.parameters.port;
          };
        };
      };

      runtimes.container.enable = true;
      runtimes.nixos.enable = true;
    };

    test = {
      programs.script = ''
        pgp-dump --version | grep -q "${pkgs.pgp-dump.version}"
        pgp-dump ${app.data."key.asc".path} | grep -q "alice@autocrypt.example"
        pgp-dump --json ${app.data."key.asc".path} | grep -q '"formatVersion": 1'
      '';

      services.script = ''
        curl="curl --retry 10 --retry-max-time 60 --retry-all-errors"
        $curl -fsS localhost:${toString app.parameters.port} | grep -q "<title>pgp-dump</title>"
        $curl -fsS localhost:${toString app.parameters.port}/examples/v4-public-key.asc | grep -q "BEGIN PGP PUBLIC KEY BLOCK"
      '';
    };
  };
}
