{
  lib,
  python3,
  stdenv,
}:

let
  mkSphinxEnv =
    extraPackages:
    python3.withPackages (
      ps:
      (with ps; [
        linkify-it-py
        sphinx
        myst-parser
        sphinx-book-theme
        sphinx-copybutton
        sphinx-design
        sphinx-sitemap
        sphinx-notfound-page
      ])
      ++ extraPackages ps
    );
in

stdenv.mkDerivation {
  pname = "_forge.docs";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ../../docs;
    fileset = lib.fileset.difference (lib.fileset.gitTracked ../../docs) (
      lib.fileset.maybeMissing ../../docs/build
    );
  };

  nativeBuildInputs = [ (mkSphinxEnv (_: [ ])) ];

  buildPhase = ''
    sphinx-build -b html -W . $out
  '';

  dontInstall = true;

  passthru = {
    inherit mkSphinxEnv;
  };

  meta = {
    description = "NGI Forge HTML documentation";
  };
}
