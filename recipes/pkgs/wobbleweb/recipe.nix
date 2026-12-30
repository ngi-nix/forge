{
  lib,
  pkgs,
  ...
}:

{
  pkgs.wobbleweb = {
    version = "1.0.0-unstable-2026-10-16";
    description = "Hybrid graphics editor and coding environment for making and sharing small-scale websites.";
    homePage = "https://wwwobble.org";
    license = lib.licenses.agpl3Plus;

    source = {
      git = "gitlab:ojack/wobble-web/5c6c0918f3a8307d98718401bbecb36d9c1f2085";
      hash = "sha256-LTTJLQSUKYc9dyrMWCDXOLJwxAnTOpzIG7gn4oyEpzg=";
    };

    build.builders.pnpm = {
      enable = true;
      pnpm = pkgs.pnpm_10;
      pnpmDepsHash = "sha256-LrD3BEoeDB410F7SXBaHaw9kysgNxRu+cUbfxZ/wfzw=";
      buildScript = "build:website";
      installDir = "website/public";
      env = {
        ASTRO_TELEMETRY_DISABLED = "1";
      };
      packages.build = with pkgs; [
        writableTmpDirAsHomeHook
      ];
    };

    build.phases.check.enable = false;

    test.script = ''
      test -f "${pkgs.wobbleweb}/index.html"
      test -f "${pkgs.wobbleweb}/docs/index.html"
    '';
  };
}
