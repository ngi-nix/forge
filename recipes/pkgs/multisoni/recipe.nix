{
  lib,
  pkgs,
  ...
}:

let
  cpmLicensesSrc = pkgs.fetchFromGitHub {
    owner = "cpm-cmake";
    repo = "CPMLicenses.cmake";
    tag = "v0.0.7";
    hash = "sha256-eD/JCODZQ6fk7Zs33nPZP7W0ufJXkxQpXR+qfzu/+X0=";
  };

  imguiSrc = pkgs.fetchFromGitHub {
    owner = "ocornut";
    repo = "imgui";
    tag = "v1.92.5";
    hash = "sha256-9A+qRsrsFxLAeDeV60qFTiBmg2XBKgERAxKZgD8AwTM=";
  };
in
{
  pkgs.multisoni = {
    version = "1.0.0-unstable-2026-06-17";
    description = "Modern and efficient real-time audio playback engine.";
    homePage = "https://codeberg.org/multisoni/multisoni";
    mainProgram = "multisoni_cmd";
    license = lib.licenses.mpl20;

    source = {
      git = "codeberg:multisoni/multisoni/00d22134fda1c558fb710153448f78358ea8ae58";
      hash = "sha256-rxydhjv+7JQRmr/x0jp0Emkwdy8kdslUGNoFlkNYAEE=";
    };

    build.builders.standard = {
      enable = true;
      packages.build = with pkgs; [
        cmake
        ninja
        pkg-config
      ];
      packages.run = with pkgs; [
        alsa-lib
        dbus
        glfw
        libGL
        libpulseaudio
        libx11
        libxrandr
        pipewire
        vulkan-headers
        vulkan-loader
        wayland
      ];
    };

    build.phases = {
      patch.script.post = ''
        cp ${pkgs.cpm-cmake}/share/cpm/CPM.cmake cmake/cpm.cmake
        cp ${pkgs.cpm-cmake}/share/cpm/CPM.cmake ui/cmake/cpm.cmake
        sed -i '/# GLFW is required on desktop/,/endif()/c\    find_package(glfw3 REQUIRED)\n  endif()' ui/cmake/dependencies.cmake
      '';

      check = {
        enable = true;
        script.main = ''
          ./test/multisoni_test --test-case-exclude="Code documentation - Device Setup"
          ./test/multisoni_internal_test
        '';
      };

      install.script.post = ''
        mkdir -p "$out/include"
        cp -r ../include/multisoni "$out/include/"
      '';
    };

    build.extraAttrs = {
      cmakeFlags = [
        "-DCPM_USE_LOCAL_PACKAGES=ON"
        "-DCPM_openal-soft_SOURCE=${pkgs.openal.src}"
        "-DCPM_miniaudio_SOURCE=${pkgs.miniaudio.src}"
        "-DCPM_doctest_SOURCE=${pkgs.doctest.src}"
        "-DCPM_CPMLicenses.cmake_SOURCE=${cpmLicensesSrc}"
        "-DCPM_imgui_SOURCE=${imguiSrc}"
        "-DALSOFT_DLOPEN=OFF"
        "-DDOCTEST_NO_INSTALL=ON"
      ];
    };

    test = {
      packages = [ pkgs.stdenv.cc ];
      script = ''
        command -v multisoni_cmd
        command -v multisoni_ui

        cat <<'EOF' > test.cpp
        #include <cassert>
        #include <vector>
        #include <multisoni/context.h>

        int main() {
          const multisoni::Settings settings;
          std::vector<multisoni::byte> buf(multisoni::Context::computeBufferSize(settings));
          assert(!buf.empty());
          multisoni::Context ctx(settings, buf);
          return 0;
        }
        EOF
        c++ -std=c++20 test.cpp -lmultisoni_common -lmultisoni_internal -o test_multisoni
        ./test_multisoni
      '';
    };
  };
}
