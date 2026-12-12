{
  lib,
  ...
}:
{
  imports = [ ./endpoints.nix ];

  options = {
    enable = lib.mkEnableOption "the resource" // {
      default = true;
      example = false;
    };

    nixosConfig = lib.mkOption {
      type = lib.types.deferredModule;
      default = { };
      description = ''
        Runtime independent configuration of the resource.

        See the list of available
        [NixOS options](https://search.nixos.org/options) .
      '';
      example = lib.literalExpression "{ services.postgresql.enable = true; }";
    };
  };
}
