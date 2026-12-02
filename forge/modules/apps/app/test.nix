{
  lib,
  specialArgs,
  ...
}:
{
  options = {
    programs = lib.mkOption {
      type = lib.types.submoduleWith {
        inherit specialArgs;
        modules = [ ./test/programs.nix ];
      };
      default = { };
      description = "Program test configuration.";
    };

    services = lib.mkOption {
      type = lib.types.submoduleWith {
        inherit specialArgs;
        modules = [ ./test/services.nix ];
      };
      default = { };
      description = "Services test configuration.";
    };
  };
}
