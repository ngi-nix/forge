{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  apps.kepler-formal = {
    displayName = "Kepler Formal";
    description = "Formal verification tool for Verilog and Naja interchange format.";
    categories = with forge-lib.categories; [
      Development
      Electronics
    ];
    usage = ''
      Kepler Formal is a CLI tool for formal verification of logic equivalence between two netlists.

      #### Example

      Download example Verilog files

      ```bash
      mkdir example-data && cd example-data

      for file in \
        tinyrocket.v \
        tinyrocket_edited.v \
        NangateOpenCellLibrary_typical.lib \
        fakeram45_1024x32.lib \
        fakeram45_64x32.lib \
        fakeram45_64x15.lib
      do wget https://raw.githubusercontent.com/keplertech/kepler-formal/refs/heads/main/example/$file
      done
      ```

      Run program

      ```bash
      kepler-formal -verilog \
        tinyrocket.v \
        tinyrocket_edited.v \
        NangateOpenCellLibrary_typical.lib \
        fakeram45_1024x32.lib \
        fakeram45_64x32.lib \
        fakeram45_64x15.lib
      ```

    '';

    links = {
      docs = "https://github.com/keplertech/kepler-formal#readme";
      source = "https://github.com/keplertech/kepler-formal";
    };

    ngi.grants = {
      Commons = [
        "Naja-LEC-TimingModelEngine"
      ];
    };

    programs = {
      packages = [
        pkgs.kepler-formal
      ];

      runtimes.shell.enable = true;
    };

    test.programs.script = ''
      kepler-formal --help | grep "Usage: kepler-formal"
    '';
  };
}
