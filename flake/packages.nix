{ forge-inputs, ... }:
{
  perSystem =
    {
      pkgs,
      ...
    }:

    {
      legacyPackages = {
        elm-watch = pkgs.callPackage packages/elm-watch.nix { };
        elm2nix = pkgs.callPackage packages/elm2nix.nix { inherit forge-inputs; };
      };
    };
}
