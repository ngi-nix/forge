{
  config,
  pkgs,
  ...
}:

let
  recipe = config.pkgs.pgp-dump-web;
in
{
  pkgs.pgp-dump-web = {
    version = "0.3.0";
    description = "Web interface for pgp-dump running in the browser via WebAssembly.";
    homePage = "https://rpgp.github.io/cli/";
    license = pkgs.pgp-dump.meta.license;

    source = {
      git = "github:rpgp/cli/pgp-dump-v${recipe.version}";
      hash = "sha256-rGIHquQyhc2lSCS8Gor32J5IS4Znr93svjeeM3ToK+0=";
    };

    build.builders.rust = {
      enable = true;
      cargoHash = "sha256-VsS+mDGD66kxwDxKEy6oXIty11vE6KyPGsQrOhaUMhs=";
      packages.build = with pkgs; [
        binaryen
        rustc.llvmPackages.lld
        trunk
        wasm-bindgen-cli
        writableTmpDirAsHomeHook
      ];
    };

    build.extraAttrs = {
      cargoTestFlags = [
        "--package"
        "pgp-dump-web"
      ];
    };

    build.phases = {
      build.script.main = ''
        pushd pgp-dump-web
        trunk build --release --offline --locked --skip-version-check --dist "$TMPDIR/dist"
        popd
      '';

      install.script.main = ''
        mkdir -p "$out/share"
        cp -r "$TMPDIR/dist" "$out/share/pgp-dump-web"
      '';
    };

    test.script = ''
      test -f "${pkgs.pgp-dump-web}/share/pgp-dump-web/index.html"
      test -f "${pkgs.pgp-dump-web}/share/pgp-dump-web/examples/v4-public-key.asc"
    '';
  };
}
