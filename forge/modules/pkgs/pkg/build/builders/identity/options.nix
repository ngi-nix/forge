{
  lib,
  ...
}:
{
  options = {
    enable = lib.mkEnableOption ''
      Identity builder to provide a derivation directly
      (eg. from Nixpkgs using `pkgs.pkgsOriginal`).
    '';
    derivation = lib.mkOption {
      type = lib.types.package;
      description = "Resulting package derivation.";
    };
  };
}
