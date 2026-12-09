{
  forge-lib,
  lib,
  pkgs,
  ...
}:
{
  pkgs.jaq = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.jaq;
    };
  };

  apps.jaq = {
    displayName = "jaq";
    description = "Data wrangling tool focusing on correctness, speed, and simplicity.";
    categories = with forge-lib.categories; [
      Development
    ];
    usage = ''
      jaq is a fast and correct reimplementation of jq for processing JSON, YAML, TOML, XML, and CSV data.

      #### Example

      Extract a field from a JSON file

      ```bash
      jaq '.name' file.json
      ```

      Transform an array

      ```bash
      echo '[1,2,3]' | jaq '[.[] * 2]'
      ```

      Filter objects by condition

      ```bash
      jaq '.[] | select(.age > 30)' data.json
      ```

      Output raw strings without JSON encoding

      ```bash
      jaq -r '.items[].name' data.json
      ```
    '';

    icon = ./icon.svg;

    links = {
      docs = "https://gedenkt.at/jaq/manual";
      source = "https://github.com/01mf02/jaq";
    };

    ngi.grants = {
      Commons = [
        "Polyglot-jaq"
      ];
      Entrust = [
        "jaq"
      ];
    };

    programs = {
      packages = [
        pkgs.jaq
      ];

      runtimes.shell.enable = true;
    };

    test.programs.script = ''
      echo '{"a": 1}' | jaq .a | grep -x 1
    '';
  };
}
