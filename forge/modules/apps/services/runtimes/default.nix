{
  specialArgs,

  lib,
  ...
}:
{
  options = {
    # Container configuration
    container = lib.mkOption {
      type = lib.types.submoduleWith {
        inherit specialArgs;
        modules = [
          ./container
          # Containers are for trying out the app, like the NixOS VM,
          # so they use default secrets.
          { useDefaultSecrets = lib.mkDefault true; }
        ];
      };
      default = { };
      description = "Container configuration.";
    };

    # NixOS/VM configuration
    nixos = lib.mkOption {
      type = lib.types.submoduleWith {
        inherit specialArgs;
        modules = [ ./nixos ];
      };
      default = { };
      description = "NixOS system configuration.";
    };
  };
}
