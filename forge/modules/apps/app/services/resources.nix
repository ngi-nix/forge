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

    role = lib.mkOption {
      internal = true;
      type = lib.types.enum [
        "backend"
        "frontend"
      ];
      default = "backend";
      description = ''
        Role of the resource relative to the service components.

        - `backend` (default): the components depend on the resource, so the
          resource starts before the components. For example a database.

        - `frontend`: the resource depends on the components, so the components
          start before the resource. For example the reverse proxy, which needs
          the components to be running and resolvable in the container network
          DNS before it can start.
      '';
    };
  };
}
