{ lib, pkgs, ... }:
{
  pkgs.wax-server = {
    maintainers = with lib.maintainers; [ themadbit ];
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.callPackage ../../_nixpkgs/wax-server.nix { };
    };
  };
}
