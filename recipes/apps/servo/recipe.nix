{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.servo = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.servo;
    };
  };

  apps.servo = {
    displayName = "Servo";
    description = "Embeddable, independent, memory-safe, modular, parallel web rendering engine.";
    categories = with forge-lib.categories; [ WebBrowser ];
    usage = ''
      Servo is a web rendering engine written in Rust, designed to be safe,
      modular, and embeddable in other applications.

      Open a URL in Servo

      ```bash
      servoshell https://servo.org
      ```
    '';

    icon = ./icon.svg;

    links = {
      website = "https://servo.org";
      docs = "https://book.servo.org/";
      source = "https://github.com/servo/servo";
    };

    ngi.grants = {
      Entrust = [
        "Servo"
        "Servo-CSS"
      ];
      Core = [
        "Servo-Benchmark"
        "Servo-Script"
        "Servo-Multiprocess"
      ];
      Review = [
        "Servo-DX"
        "Servo-Multibrowsing"
      ];
      Commons = [
        "Servo-ServiceWorker-WebAPI"
        "Servo-Editability"
        "Servo-multimedia"
        "Servo-writingmodes"
      ];
    };

    programs = {
      mainPackage = pkgs.servo;

      packages = [
        pkgs.servo
      ];

      runtimes.shell.enable = true;
      runtimes.program.enable = true;
    };

    test.programs.script = ''
      # Capture output first so grep -q closing the pipe early does not trigger a broken pipe panic
      version=$(servoshell --version 2>&1)
      grep -qE "[0-9]+\.[0-9]+" <<< "$version"
    '';
  };
}
