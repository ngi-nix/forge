{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  pkgs.wayland-protocols = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.wayland-protocols;
    };
  };

  apps.wayland-protocols = {
    displayName = "Wayland Protocols";
    description = "Wayland protocol extensions including input method and text input specifications.";
    longDescription = ''
      wayland-protocols contains Wayland protocols that add functionality not available in the Wayland core protocol, including input-method and text-input protocols for non-Latin scripts and mobile Linux.
    '';
    categories = with forge-lib.categories; [
      Development
      System
    ];
    icon = ./icon.svg;
    usage = ''
      This package does not ship standalone executables; it provides Wayland
      protocol specifications and headers for use as a build dependency.

      ##### Use in a Nix development shell (`mkShell`)

      Add `wayland-protocols` alongside `pkg-config` and `wayland-scanner` in a
      `shell.nix` or `flake.nix` `devShell` so Nix's setup hooks populate
      `PKG_CONFIG_PATH` automatically:

      ```nix
      { pkgs ? import <nixpkgs> {} }:

      pkgs.mkShell {
        nativeBuildInputs = with pkgs; [
          pkg-config
          wayland-scanner
        ];
        buildInputs = with pkgs; [
          wayland-protocols
        ];
      }
      ```

      Inside `nix develop` (or) `nix-shell`, build tools like meson and cmake or `pkg-config` can then locate the protocol XMLs and headers:

      ```bash
      pkg-config --variable=pkgdatadir wayland-protocols
      pkg-config --variable=includedir wayland-protocols
      ```

      ##### Use in a Nix package derivation

      ```nix
      stdenv.mkDerivation {
        nativeBuildInputs = [ pkg-config wayland-scanner ];
        buildInputs = [ wayland-protocols ];
      }
      ```
    '';

    links = {
      website = "https://gitlab.freedesktop.org/wayland/wayland-protocols";
      source = "https://gitlab.freedesktop.org/wayland/wayland-protocols";
    };

    ngi.grants = {
      Core = [
        "WaylandInput"
      ];
    };

    programs = {
      packages = [
        pkgs.wayland-protocols
      ];

      runtimes.shell.enable = true;
    };

    test.programs = {
      script = ''
        export PKG_CONFIG_PATH="${pkgs.wayland-protocols}/share/pkgconfig"
        ${lib.getExe pkgs.pkg-config} --exists wayland-protocols

        pkgdatadir=$(${lib.getExe pkgs.pkg-config} --variable=pkgdatadir wayland-protocols)
        includedir=$(${lib.getExe pkgs.pkg-config} --variable=includedir wayland-protocols)

        xmls=$(find "$pkgdatadir" -name "*.xml")
        headers=$(find "$includedir/wayland-protocols" -name "*-enum.h")

        grep -q "input-method" <<< "$xmls"
        grep -q "text-input" <<< "$xmls"
        grep -q "input-method" <<< "$headers"
        grep -q "text-input" <<< "$headers"
      '';
    };
  };
}
