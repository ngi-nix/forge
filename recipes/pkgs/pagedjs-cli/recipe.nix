{
  pkgs,
  lib,
  ...
}:

{
  pkgs.pagedjs-cli = {
    version = "0-unstable-2026-01-05";
    description = "Command line interface for Pagedjs PDF renderer.";
    homePage = "https://pagedjs.org";
    mainProgram = "pagedjs-cli";
    license = lib.licenses.mit;

    # The wrapper below runs Chromium (`${pkgs.chromium}` in its install
    # script), and Chromium is only packaged for the CPUs Google ships it for:
    # `pkgs/applications/networking/browsers/chromium/common.nix` throws "no
    # chromium Rosetta Stone entry for cpu: <name>" for anything else, so the
    # package cannot be instantiated for a target such as riscv64.
    # `lib.meta.availableOn` is no help, Chromium's `meta.platforms` is all of
    # Linux; instantiate it instead.
    broken =
      let
        available = builtins.tryEval (pkgs.chromium.drvPath != "");
      in
      !(available.success && available.value);

    source = {
      git = "github:pagedjs/pagedjs-cli/1fc8c8956d665347a6a105c927be405a3ac462d6";
      hash = "sha256-393Q2B64lIPSYIckPOqVdhhQiHKcUE1jOpsYlFsiJvg=";
    };

    build.builders.npm = {
      enable = true;
      packages = {
        build = [
          pkgs.nodejs_22
          pkgs.makeWrapper
        ];
        run = [
          pkgs.chromium
        ];
      };
      npmDepsHash = "sha256-h3R+L9gROCqvKpzTg9woI0Om1J5Eo4NA1FCXjfnjwdU=";
      npmInstallFlags = [ "--ignore-scripts" ];
    };

    build.env = {
      # Skip Puppeteer's Chrome download during dependency installation
      PUPPETEER_SKIP_DOWNLOAD = true;
    };

    build.phases = {
      # Wrap the binary to set Chromium path
      # Launch browser with no sandboxing
      install.script.post = ''
        mkdir -p $out/lib/node_modules/pagedjs-cli/docker-userdata

        wrapProgram $out/bin/pagedjs-cli \
          --set PUPPETEER_EXECUTABLE_PATH "${pkgs.chromium}/bin/chromium" \
          --add-flags "--browserArgs --no-sandbox"
      '';
    };

    test.script = ''
      pagedjs-cli --help | grep -q "Usage:"
    '';
  };
}
