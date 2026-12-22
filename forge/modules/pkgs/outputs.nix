# Flake outputs of packages: `packages."pkgs.<name>"`, built from
# `config.forge.pkgs`.
{
  config,
  lib,
  forge-lib,
  pkgs,
  ...
}:
{
  config =
    let
      enabledPkgs = lib.filterAttrs (_: pkg: !pkg.broken && pkg.enable) config.forge.pkgs;

      handleUnfree = forge-lib.handleUnfree pkgs;

      packagesWithNamespace = pkgs.callPackage (forge-lib.flakePackagesWithNamespace {
        namespace = "pkgs";
        derivations = lib.mapAttrs (_packageName: handleUnfree) enabledPkgs;
      }) { };
    in
    {
      inherit (packagesWithNamespace) packages;
    };
}
