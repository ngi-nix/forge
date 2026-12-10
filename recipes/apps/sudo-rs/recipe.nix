{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.sudo-rs = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.sudo-rs;
    };
  };

  apps.sudo-rs = {
    displayName = "sudo-rs";
    description = "Memory-safe implementation of sudo and su.";
    categories = with forge-lib.categories; [
      Development
      Security
      System
    ];
    usage = ''
      sudo-rs is a memory-safe Rust reimplementation of the sudo and su utilities.

      #### Example

      Run a command as root

      ```
      sudo <command>
      ```

      Switch to another user

      ```
      su - <username>
      ```

      Edit the sudoers file safely

      ```
      visudo
      ```
    '';

    icon = ./icon.svg;

    links = {
      docs = "https://github.com/trifectatechfoundation/sudo-rs/tree/main/docs";
      source = "https://github.com/trifectatechfoundation/sudo-rs";
    };

    ngi.grants = {
      Commons = [
        "sudo-rs-FreeBSD-compat"
      ];
      Core = [
        "sudo-rs"
      ];
    };

    programs = {
      mainPackage = pkgs.sudo-rs;

      packages = [
        pkgs.sudo-rs
      ];

      runtimes.program.enable = true;
      runtimes.shell.enable = true;
    };

    test.programs.script = ''
      # `sudo` needs the setuid bit, which the test can't have
      visudo --version | grep "visudo-rs"
    '';
  };
}
