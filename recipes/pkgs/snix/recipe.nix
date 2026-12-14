{
  lib,
  pkgs,
  config,
  ...
}:
let
  recipe = config.pkgs.snix;
in
{
  pkgs.snix = {
    version = "0-unstable-2026-11-28";
    description = "Modern Rust re-implementation of the components of the Nix package manager.";
    homePage = "https://snix.dev";
    license = lib.licenses.mit;

    source = {
      git = "git:https://git.snix.dev/snix/snix.git?rev=1ec7a4a4666342e07b7eb9eaf90fa9913ec8fd92";
      hash = "sha256-Li3CTDBZX9bRKKrHLaOk5IrcirCl84to9aIUJC+6pNk=";
    };

    build.builders.rust = {
      enable = true;
      cargoHash = "sha256-cdyxIPGsfq64CyWeHqR8FR5qoUAycyTOSSNeMDJGulo=";
      packages = with pkgs; {
        build = [
          pkg-config
          protobuf
        ];
        run = [
          zstd
        ];
        check = [ cacert ];
      };
    };

    build.phases = {
      unpack.script.post = ''
        sourceRoot="$sourceRoot/snix"
      '';

      patch.patches = [
        ./0001-fix-ui-test.patch
      ];

      check.script.pre = ''
        export SSL_CERT_FILE="${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
        export NIX_SSL_CERT_FILE="$SSL_CERT_FILE"
      '';
    };

    # Pulled from the snix dev shell
    build.env.SNIX_BUILD_SANDBOX_SHELL =
      if pkgs.stdenv.hostPlatform.isLinux then
        lib.getExe' pkgs.busybox-sandbox-shell "busybox"
      else
        "/bin/sh";

    test.script = ''
      snix --version | grep -q "${recipe.version}"
    '';
  };
}
