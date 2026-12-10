{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  apps.bang = {
    displayName = "BANG";
    description = "Binary Analysis Next Generation framework for recursive unpacking and analysis of binary files.";
    categories = with forge-lib.categories; [
      BinaryAnalysis
      Development
    ];
    usage = ''
      BANG recursively unpacks and classifies binary files, supporting 220+ formats
      including firmware images, archives, file systems, and executables.

      #### Scan a binary file

      ```bash
      bang scan -u /tmp/bang-results /path/to/firmware.bin
      ```

    '';

    icon = ./icon.svg;

    links = {
      docs = "https://github.com/armijnhemel/binaryanalysis-ng/tree/master/doc";
      source = "https://github.com/armijnhemel/binaryanalysis-ng";
    };

    ngi.grants = {
      Review = [
        "BANG-Kaitai"
      ];
    };

    programs = {
      packages = [
        pkgs.bang
      ];

      runtimes.shell.enable = true;
    };

    test.programs.script = ''
      bang --help | grep "Usage: bang"
    '';
  };
}
