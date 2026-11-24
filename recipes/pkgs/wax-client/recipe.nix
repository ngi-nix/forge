{ lib, pkgs, ... }:
{
  pkgs.wax-client = {
    maintainers = with lib.maintainers; [ themadbit ];
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.callPackage ../../_nixpkgs/wax-client.nix { };
    };
  };
}
