{
  lib,
  ...
}:
{
  options = {
    program = {
      enable = lib.mkEnableOption "the program runtime";
    };
    shell = {
      enable = lib.mkEnableOption "the shell runtime";
    };
  };
}
