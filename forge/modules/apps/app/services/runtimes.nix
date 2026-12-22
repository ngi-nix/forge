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
        modules = [ ./runtimes/container.nix ];
      };
      default = { };
      description = "Container configuration.";
    };

    # NixOS/VM configuration
    nixos = lib.mkOption {
      type = lib.types.submoduleWith {
        inherit specialArgs;
        modules = [ ./runtimes/nixos.nix ];
      };
      default = { };
      description = "NixOS system configuration.";
    };
  };
}
