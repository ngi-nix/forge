{ lib, ... }:
{
  options = {
    name = lib.mkOption {
      type = lib.types.str;
      description = "The category name.";
      internal = true;
    };
    description = lib.mkOption {
      type = lib.types.str;
      description = "The category description.";
      internal = true;
    };
  };
}
