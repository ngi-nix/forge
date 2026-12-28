{
  forge-lib,
  pkgs,
  config,
  ...
}:
let
  app = config.apps.graphite;
  usageSnippets = forge-lib.snippets.usage app;
in
{
  pkgs.graphite = {
    unfree = true;
    build.builders.identity = {
      enable = true;
      # Graphite's CEF bindings (`cef-dll-sys` crate) require CEF 156, but
      # Nixpkgs provides older CEF. Graphite crashes on start with
      # "Request for unsupported CEF API version".
      # TODO remove when https://github.com/NixOS/nixpkgs/pull/604784 and subsequent bump to cef-binary lands
      # see https://github.com/NixOS/nixpkgs/pulls?q=sort%3Aupdated-desc+is%3Apr+cef+in%3Atitle
      derivation = pkgs.pkgsOriginal.graphite.override {
        cef-binary =
          (pkgs.pkgsOriginal.cef-binary.override {
            version = "156.0.15";
            gitRevision = "cf671c0";
            chromiumVersion = "156.0.8078.80";
            srcHashes = {
              aarch64-linux = "sha256-gGZjqeyiqPe+GFSAzn53nFhktc3VK9d0iQU72xkz/rg=";
              x86_64-linux = "sha256-aHP5dbsEcxZoDqGDmYDtW9TDPIzUzkV2HJQhGFZgU4g=";
            };
          }).overrideAttrs
            (old: {
              # CEF 156 doesn't ship libEGL.so and libGLESv2.so anymore.
              installPhase = pkgs.lib.concatStringsSep "\n" (
                pkgs.lib.filter (
                  line: !(pkgs.lib.hasInfix "libEGL.so" line || pkgs.lib.hasInfix "libGLESv2.so" line)
                ) (pkgs.lib.splitString "\n" old.installPhase)
              );
            });
      };
    };
  };

  apps.graphite = {
    displayName = "Graphite";
    description = "Free, open source vector graphics editor and animation engine.";
    longDescription = ''
      Graphite is a vector and raster graphics editor with a fully
      nondestructive editing workflow, combining layer-based compositing with
      node-based generative design.
    '';
    usage = ''
      First, ${usageSnippets.run-program} or ${usageSnippets.run-shell}.
    '';

    links = {
      website = "https://graphite.art";
      source = "https://github.com/GraphiteEditor/Graphite";
      docs = "https://graphite.art/learn";
    };

    icon = ./icon.svg;

    ngi.grants = {
      Commons = [
        "Graphite"
      ];
    };

    programs = {
      mainPackage = pkgs.graphite;
      packages = [ pkgs.graphite ];
      runtimes.program.enable = true;
      runtimes.shell.enable = true;
    };

    # graphite is in alpha stage, so no version number yet.
    test.programs.script = ''
      graphite --version | grep -q "graphite"
    '';
  };
}
