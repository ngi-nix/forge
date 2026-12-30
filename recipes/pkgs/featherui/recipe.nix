{
  lib,
  pkgs,
  ...
}:

let
  gfxDeps = with pkgs; [
    libx11
    libxcursor
    libxrandr
    libxi
    libxcb
    libxkbcommon
    wayland
    fontconfig
    vulkan-loader
    libGL
  ];
in
{
  pkgs.featherui = {
    version = "0.4.0";
    description = "Reactive data-driven GPU UI framework in Rust, bundled with example showcases.";
    homePage = "https://github.com/Fundament-Institute/feather-ui";
    mainProgram = "basic-rs";
    license = lib.licenses.asl20;

    source = {
      git = "github:Fundament-Institute/feather-ui/v0.4";
      hash = "sha256-Viwi5P1S8JchOBEW7C38rbj0jQuH8LgEhf2K+egPQCk=";
    };

    build.builders.rust = {
      enable = true;
      cargoHash = "sha256-5jBSMZ2Ga+TE25d8Ee40erwaQkpkEKcO1FZRZ78JfW0=";
      cargoBuildFlags = [
        "--package"
        "feather-ui"
        "--examples"
      ];
      packages.build = with pkgs; [
        makeWrapper
        pkg-config
      ];
      packages.run = gfxDeps;
    };

    build.extraAttrs = {
      cargoPatches = [ ./fix-luajit-src-url.patch ];
      # test_basic requires an EGL/Vulkan graphical display unavailable in the Nix sandbox
      cargoTestFlags = [
        "--package"
        "feather-ui"
        "--lib"
        "--"
        "--skip"
        "test_basic"
      ];
    };

    build.phases.build.script.post = ''
      cargo build -j "$NIX_BUILD_CORES" --target ${pkgs.stdenv.hostPlatform.rust.rustcTargetSpec} --offline --profile release --package calculator-rs --bin calculator-rs
    '';

    build.phases.install.script.post = ''
      mkdir -p "$out/bin" "$out/share/featherui"
      find target/*/release/examples -maxdepth 1 -type f -executable ! -name '*.so' -exec cp {} "$out/bin/" \;
      find target/*/release -maxdepth 1 -name calculator-rs -type f -executable -exec cp -n {} "$out/bin/" \;
      cp premul_test.png FRI_logo.svg test_color.png dice.jxl "$out/share/featherui/"

      for bin in "$out"/bin/*; do
        args=(--prefix LD_LIBRARY_PATH : "/run/opengl-driver/lib:${lib.makeLibraryPath gfxDeps}")
        if [ "$(basename "$bin")" = "image-rs" ]; then
          args+=(--chdir "$out/share/featherui")
        fi
        wrapProgram "$bin" "''${args[@]}"
      done
    '';

    test.script = ''
      for bin in basic-rs basic-lua clock-lua graph-rs grid-rs image-rs list-rs paragraph-rs textbox-rs calculator-rs; do
        command -v "$bin" > /dev/null
      done
    '';
  };
}
