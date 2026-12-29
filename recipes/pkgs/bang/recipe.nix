{
  lib,
  pkgs,
  ...
}:
let
  # pyahocorasick must be compiled in bytes mode for bang to work
  pyahocorasick-bytes = pkgs.python3Packages.pyahocorasick.overridePythonAttrs (old: {
    env = (old.env or { }) // {
      AHOCORASICK_BYTES = "1";
    };
  });
in
{
  pkgs.bang = {
    version = "0-unstable-2026-11-26";
    description = "Binary Analysis Next Generation framework for recursive unpacking and analysis of binary files.";
    homePage = "https://github.com/armijnhemel/binaryanalysis-ng";
    mainProgram = "bang";
    license = lib.licenses.gpl3Only;

    source = {
      git = "github:armijnhemel/binaryanalysis-ng/335eb15dc4437e18f214312bf679dc25df2f93fc";
      hash = "sha256-OhaesP4+1ZapQGrUhxUrZ7MsM/EwCG3YGGSywsJvP34=";
    };

    build.builders.python = {
      enable = true;
      packages.build-system = with pkgs.python3Packages; [
        setuptools
        wheel
      ];
      packages.build = [
        pkgs.kaitai-struct-compiler
      ];
      packages.dependencies = with pkgs.python3Packages; [
        deepdiff
        kaitaistruct
        parameterized
        tlsh
        python-snappy
        pillow
        lz4
        icalendar
        dockerfile-parse
        defusedxml
        mutf8
        brotli
        pyaxmlparser
        pyyaml
        telfhash
        python-lzo
        zstd
        protobuf
        click
        rich
        pyahocorasick-bytes
      ];
      # The upstream test suite imports modules that were deleted/renamed
      # (UnpackResults, bang.signatures) and has never been updated.
      # Tests are disabled until upstream fixes the test suite.
      # packages.check = with pkgs.python3Packages; [
      #   pytestCheckHook
      # ];
      relaxDeps = [
        "kaitaistruct"
        "python-tlsh"
      ];
      importsCheck = [ "bang" ];
    };

    # Upstream setup.cfg names the project binaryanalysis-ng rather than bang.
    build.extraAttrs.dontCheckPythonMetadata = true;

    build.phases = {
      patch.script.post = ''
        # setup.cfg lists python-tlsh but nixpkgs provides it as tlsh
        substituteInPlace setup.cfg \
          --replace-fail "python-tlsh" "tlsh"

        # bang package uses implicit namespace packages (no __init__.py),
        # so switch to find_namespace_packages to ensure it's included in the wheel
        substituteInPlace setup.cfg \
          --replace-fail "packages = find:" "packages = find_namespace:"

        # pytest is incorrectly listed in install_requires upstream
        substituteInPlace setup.cfg \
          --replace-fail $'\tpytest\n' ""
      '';

      build.script.pre = ''
        # Compile Kaitai Struct .ksy parsers to Python (bang/parsers/**/*.py)
        make -C src
      '';
    };

    test.script = ''
      echo "Test data" > test-file.txt
      bang scan -v -u bang-results ./test-file.txt
    '';
  };
}
