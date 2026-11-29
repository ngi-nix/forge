{
  lib,
  python3,
  stdenv,
}:

let
  python = python3.override {
    packageOverrides = _self: super: {
      # TOOD remove once https://github.com/NixOS/nixpkgs/pull/595131 is available in nixpkgs
      sphinx-sitemap = super.sphinx-sitemap.overridePythonAttrs (prev: {
        patches = (prev.patches or [ ]) ++ [
          ./fix-sphinx-sitemap.patch
        ];
      });
    };
  };

  sphinxEnv = python.withPackages (
    ps: with ps; [
      linkify-it-py
      sphinx
      myst-parser
      sphinx-book-theme
      sphinx-copybutton
      sphinx-design
      sphinx-sitemap
      sphinx-notfound-page
    ]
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

  nativeBuildInputs = [ sphinxEnv ];

  buildPhase = ''
    sphinx-build -b html -W . $out
  '';

  dontInstall = true;

  meta = {
    description = "NGI Forge HTML documentation";
  };
}
