{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.pijul = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.pijul;
    };
  };

  apps.pijul = {
    displayName = "Pijul";
    description = "Modern patch-based distributed version control system.";
    categories = with forge-lib.categories; [
      Development
    ];
    usage = ''
      Pijul is a distributed version control system based on a mathematical theory
      of patches, where independent changes always commute.

      #### Example

      Initialise a new repository

      ```
      pijul init
      ```

      Track files and record a change

      ```
      pijul add src/
      pijul rec -m "initial commit"
      ```

      Clone a remote repository

      ```
      pijul clone https://nest.pijul.com/pijul/pijul
      ```

      Push and pull changes

      ```
      pijul push origin
      pijul pull origin
      ```

      View change history

      ```
      pijul log
      ```
    '';

    links = {
      website = "https://pijul.org";
      docs = "https://pijul.org/manual/introduction.html";
      source = "https://nest.pijul.com/pijul/pijul";
    };

    ngi.grants = {
      Core = [
        "Pijul"
        "Pijul-Hybrid"
      ];
    };

    programs = {
      packages = [
        pkgs.pijul
        pkgs.openssh
      ];

      runtimes.shell.enable = true;
    };

    test.programs.script = ''
      pijul --version

      mkdir test-repo
      cd test-repo
      export HOME=$(pwd)
      export EDITOR=true

      pijul init
      mkdir src
      touch src/test.txt

      pijul add src --recursive

      ssh-keygen -t ed25519 -f id_ed25519 -N ""
      eval $(ssh-agent -s)
      ssh-add id_ed25519
      pijul identity new tester --no-link --display-name "Test User" --email "test@example.com"
      pijul rec -m "initial commit"

      pijul log | grep -q initial
    '';
  };
}
