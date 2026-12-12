{
  lib,
  pkgs,
  ...
}:

{
  pkgs.kepler-formal = {
    version = "0-unstable-2026-11-26";
    description = "Formal Verification tool for Verilog and Naja interchange format.";
    homePage = "https://github.com/keplertech/kepler-formal";
    mainProgram = "kepler-formal";
    license = lib.licenses.gpl3Only;

    source = {
      git = "github:keplertech/kepler-formal/3f1648b8981367ab5656c1d3a287421596e8c606";
      submodules = true;
      hash = "sha256-oA4r89ZLt2KV+Wy8v7bRrvxjCBHuWqCGpAA/YLKGdyI=";
    };

    build.builders.standard = {
      enable = true;
      packages.build = [
        pkgs.bison
        pkgs.boost
        pkgs.capnproto
        pkgs.cmake
        pkgs.flex
        pkgs.onetbb
        pkgs.pkg-config
        pkgs.python3
        pkgs.zlib
      ];
      packages.run = [
        pkgs.flex
        pkgs.boost
        pkgs.capnproto
        pkgs.onetbb
        pkgs.python3
        pkgs.zlib
        pkgs.spdlog
      ];
      packages.check = [
        pkgs.ctestCheckHook
      ];
    };

    build.phases = {
      check.enable = true;
      patch.script.post = ''
        find thirdparty/naja/thirdparty/slang \( -name "*.cpp" -o -name "*.h" -o -name "*.hpp" \) -exec sed -i 's|#include <fmt/core.h>|#include <fmt/core.h>\n#include <fmt/format.h>\n#include <fmt/ranges.h>|g' {} +
      '';
    };

    build.extraAttrs = {
      # Tests use shared tmpDir paths and are not safe to run in parallel
      ctestFlags = [ "-j1" ];
    };

    test.script = ''
      kepler-formal --help | grep "Usage: kepler-formal"
    '';
  };
}
