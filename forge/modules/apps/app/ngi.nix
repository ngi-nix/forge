{
  lib,
  specialArgs,
  ...
}:
{
  options = {
    grants = lib.mkOption {
      type = lib.types.submoduleWith {
        inherit specialArgs;
        modules = [ ./ngi/grants.nix ];
      };
      default = { };
      description = "NGI grants supporting this project.";
    };
  };
}
