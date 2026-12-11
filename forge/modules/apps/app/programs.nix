{
  config,
  lib,
  ...
}:
{
  options = {
    packages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = "Packages to include in the _shell_ runtime.";
      example = lib.literalExpression "[ pkgs.curl pkgs.jq ]";
    };

    runtimes = lib.mkOption {
      type = lib.types.submoduleWith {
        modules = [ ./programs/runtimes.nix ];
      };
      default = { };
      description = "Program runtimes.";
    };

    mainPackage = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      description = "Package launched by the _program_ runtime.";
      example = lib.literalExpression "pkgs.hello";
    };

    mainProgram = lib.mkOption {
      type = lib.types.str;
      internal = true;
      readOnly = true;
      default = config.mainPackage.meta.mainProgram or "";
      defaultText = lib.literalExpression ''config.mainPackage.meta.mainProgram or ""'';
      description = "Name of the main program of the `mainPackage`.";
    };
  };
}
