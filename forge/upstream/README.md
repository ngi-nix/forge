# Files from Nixpkgs

The files in this directory are copies of files that are not in Nixpkgs yet.
They have the same relative path as in Nixpkgs. Remove a file when the pinned
Nixpkgs has it.

- `lib/modules/generic/command-line.nix`: from the `portable-argv-nested`
  branch of https://github.com/KiaraGrouwstra/nixpkgs at
  045fdc2b07548ede98599141ddfa00624d9e2f4b. See
  https://github.com/NixOS/nixpkgs/pull/583340.
- `pkgs/pkgs-lib/config-files.nix` and `pkgs/pkgs-lib/generated-files.nix`:
  from the `portable-argv-config` branch of
  https://github.com/KiaraGrouwstra/nixpkgs at e7a8baa3b1577b1a74aeb7eecf87c6709ca44427. See
  https://github.com/NixOS/nixpkgs/pull/577887.
