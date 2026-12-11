{ pkgs, ... }:
{
  pkgs.pagedjs-microservice = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.callPackage ../../_nixpkgs/pagedjs-microservice.nix { };
    };
  };
}
