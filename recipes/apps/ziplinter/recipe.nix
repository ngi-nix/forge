{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  apps.ziplinter = {
    displayName = "Ziplinter";
    description = "ZIP file analyzer that outputs detailed archive metadata as JSON.";
    categories = with forge-lib.categories; [
      BinaryAnalysis
    ];
    usage = ''
      Ziplinter reads a ZIP archive and outputs detailed metadata about its contents as JSON.

      #### Example

      Run ziplinter against a ZIP file

      ```
      ziplinter archive.zip
      ```

      The output is a JSON object with a `"contents"` key listing all archived files along
      with their compression method, sizes, and other metadata.
    '';

    links = {
      docs = "https://github.com/trifectatechfoundation/ziplinter#readme";
      source = "https://github.com/trifectatechfoundation/ziplinter";
    };

    ngi.grants = {
      Commons = [
        "ZipLinting"
      ];
    };

    programs = {
      packages = [
        pkgs.ziplinter
      ];

      runtimes.shell.enable = true;
    };

    test.programs = {
      packages = [ pkgs.zip ];
      script = ''
        echo hello > hello.txt
        zip hello.zip hello.txt
        ziplinter hello.zip | grep '"contents"'
      '';
    };
  };
}
