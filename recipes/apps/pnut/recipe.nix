{
  forge-lib,
  lib,
  pkgs,
  ...
}:
{
  apps.pnut = {
    displayName = "Pnut";
    description = "C to POSIX shell transpiler for reproducible and auditable bootstrapping of GCC from a minimal seed.";
    categories = with forge-lib.categories; [
      Security
    ];
    usage = ''
      Pnut transpiles C source code to POSIX shell scripts, enabling
      reproducible and auditable bootstrapping of GCC from a minimal seed.

      #### Transpile a C file to shell

      ```bash
      pnut input.c > output.sh
      chmod +x output.sh
      ```

      #### Bootstrap pnut itself

      ```bash
      pnut pnut.c > pnut-bootstrap.sh
      chmod +x pnut-bootstrap.sh
      ```
    '';

    links = {
      website = "https://pnut.sh";
      docs = "https://github.com/udem-dlteam/pnut#readme";
      source = "https://github.com/udem-dlteam/pnut";
    };

    ngi.grants = {
      Commons = [
        "Pnut"
        "Pnut-architectures"
      ];
    };

    programs = {
      packages = [
        pkgs.pnut
      ];

      runtimes.shell.enable = true;
    };

    test.programs.script = ''
      # Compile a C program to a shell script, and run it
      echo 'int main() { putchar(65); putchar(10); return 0; }' > hello.c
      pnut hello.c > hello.sh
      sh hello.sh | grep -x A
    '';
  };
}
