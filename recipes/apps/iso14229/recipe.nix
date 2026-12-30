{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.iso14229;
  usageSnippets = forge-lib.snippets.usage app;
in

{
  pkgs.iso14229 = {
    build.builders.identity = {
      enable = true;
      # TODO: remove once packaged in nixpkgs
      derivation = pkgs.callPackage ../../_nixpkgs/iso14229/package.nix { };
    };
  };

  apps.iso14229 = {
    displayName = "iso14229";
    description = "ISO 14229 (UDS - Unified Diagnostic Services) server and client C library.";
    longDescription = ''
      iso14229 is an embeddable C implementation of ISO 14229-1 (Unified Diagnostic Services)
      supporting both UDS servers and clients over Linux ISO-TP sockets, SocketCAN (via embedded
      isotp-c), or custom transports with static memory allocation.
    '';

    categories = with forge-lib.categories; [
      Development
      Electronics
      Engineering
    ];

    icon = ./icon.svg;

    usage = ''
      `iso14229` is a C library rather than a standalone executable. The package provides
      the header (`iso14229.h`), compiled library (`libiso14229.so`) with `pkg-config`
      metadata, and standalone single-file C source (`iso14229.c`).

      ##### Use in a Nix development shell (`mkShell`)

      Add `iso14229` alongside `pkg-config` in a `shell.nix` or `flake.nix` `devShell` so Nix's
      setup hooks populate `PKG_CONFIG_PATH`:

      ```nix
      { pkgs ? import <nixpkgs> {} }:

      pkgs.mkShell {
        nativeBuildInputs = with pkgs; [
          pkg-config
        ];
        buildInputs = with pkgs; [
          iso14229
        ];
      }
      ```

      Inside the shell, verify compiler and linker flags with `pkg-config`:

      ```bash
      pkg-config --cflags --libs iso14229
      ```

      Or compile and link a small UDS test program against `libiso14229`:

      ```c file ${app.data."main.c".name}
      ${app.data."main.c"}
      ```

      ```bash
      cc ${app.data."main.c".name} $(pkg-config --cflags --libs iso14229) -o uds_app
      ./uds_app
      ```

      ##### Direct source integration (embedded targets)

      `libiso14229.so` is compiled for Linux ISO-TP and SocketCAN. For bare-metal or RTOS
      targets, or when customizing compile-time preprocessor options (such as `-DUDS_SYS=...`
      or `-DUDS_SERVER_SEND_BUF_SIZE=300`), copy `iso14229.h` and `iso14229.c` into your
      project and compile them directly:

      ```bash
      prefix=$(pkg-config --variable=prefix iso14229)
      cp "$prefix/include/iso14229.h" "$prefix/share/iso14229/iso14229.c" .
      ```

      Alternatively, ${usageSnippets.run-shell} to put the package in a temporary shell environment.

      ${usageSnippets.see-docs}
    '';

    links = {
      docs = "https://driftregion.github.io/iso14229/";
      source = "https://github.com/driftregion/iso14229";
      website = "https://driftregion.github.io/iso14229/";
    };

    ngi.grants = {
      Core = [
        "iso14229"
      ];
    };

    data = {
      "main.c" = ''
        #include <iso14229.h>
        #include <stdio.h>

        int main(void) {
            UDSServer_t srv;
            UDSClient_t client;
            if (UDSServerInit(&srv) != UDS_OK || UDSClientInit(&client) != UDS_OK) {
                return 1;
            }
            printf("iso14229 %s: %s\n", UDS_LIB_VERSION, UDSEventToStr(UDS_EVT_Poll));
            return 0;
        }
      '';
    };

    programs = {
      packages = [
        pkgs.iso14229
      ];

      runtimes.shell.enable = true;
    };

    test.programs = {
      script = ''
        export PKG_CONFIG_PATH="${pkgs.iso14229}/lib/pkgconfig"
        ${lib.getExe pkgs.pkg-config} --exists iso14229

        includedir=$(${lib.getExe pkgs.pkg-config} --variable=includedir iso14229)
        libdir=$(${lib.getExe pkgs.pkg-config} --variable=libdir iso14229)
        test -f "$includedir/iso14229.h"
        test -f "${pkgs.iso14229}/share/iso14229/iso14229.c"

        ${pkgs.stdenv.cc}/bin/cc ${app.data."main.c".path} \
          $(${lib.getExe pkgs.pkg-config} --cflags --libs iso14229) \
          -Wl,-rpath,"$libdir" \
          -o uds_app
        ./uds_app | grep -q "UDS_EVT_Poll"
      '';
    };
  };
}
