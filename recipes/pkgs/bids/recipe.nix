{
  config,
  pkgs,
  lib,
  ...
}:
let
  recipe = config.pkgs.bids;
  # TODO remove once typecode-libmagic metadata version fix is available in nixpkgs
  typecode-libmagic = pkgs.python3Packages.typecode-libmagic.overridePythonAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace setup.py \
        --replace-fail "version='5.39.210531'" "version='${old.version}'"
    '';
  });
  typecode =
    (pkgs.python3Packages.typecode.override { inherit typecode-libmagic; }).overridePythonAttrs
      (old: {
        # TODO remove once https://github.com/NixOS/nixpkgs/pull/577741 is available
        disabledTests = (old.disabledTests or [ ]) ++ [
          # fails due to change in file (libmagic) 5.48
          "test_archive_squashfs_lzo"
          "test_archive_squashfs_xz"
        ];
      });
in
{
  pkgs.bids = {
    version = "0.3.1";
    description = "Tooling to analyse ELF binaries and extract key features for indexing and searching.";
    homePage = "https://github.com/APH10/BIDS";
    mainProgram = "bids-analyser";
    license = lib.licenses.asl20;

    source = {
      git = "github:APH10/BIDS/v${recipe.version}";
      hash = "sha256-2uuaovTQ8tLcGY3XII4Iws1wg7GYseM73LE7nXIkD6o=";
    };

    build.builders.python = {
      enable = true;
      packages = {
        build-system = [ pkgs.python3Packages.setuptools ];
        dependencies =
          (with pkgs.python3Packages; [
            pyelftools
            lib4sbom
            tantivy
            textual
          ])
          ++ [
            typecode-libmagic
            typecode
          ];
      };
    };

    # Upstream setup.py names the package bids-analyser rather than bids.
    build.extraAttrs.dontCheckPythonMetadata = true;

    build.phases = {
      patch.script.post = ''
        # using typecode-libmagic instead of typecode-libmagic-system-provided
        # as typecode-libmagic nix packages already uses system provided library from pkgs.file
        substituteInPlace requirements.txt \
          --replace-fail "typecode-libmagic-system-provided; python_version >= \"3.10\"" "typecode-libmagic; python_version >= \"3.10\""
      '';
    };

    test.script = ''
      version=${recipe.version}
      bids-analyser --version | grep -q $version
      bids-scan --version | grep -q $version
      bids-search --version | grep -q $version
      sbom4bids --version | grep -q $version
    '';
  };
}
