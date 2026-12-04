{
  lib,
  pkgs,
  ...
}:
{
  imports = [
    (lib.modules.importApply ../builder.nix {
      name = "pythonModule";
      imports = module/options.nix;
      mkDerivation = pkgs.python3Packages.buildPythonPackage;
      # buildPythonPackage defaults to true for __structuredAttrs and strictDeps, as well as forge
      # drop our defaults to avoid eval warnings
      excludeSharedAttrs = [
        "__structuredAttrs"
        "strictDeps"
      ];
      attrs = builder: finalAttrs: previousAttrs: {
        format = "pyproject";
        inherit (builder)
          disabledTests
          ;
        inherit (builder.packages)
          build-system
          dependencies
          optional-dependencies
          ;
        pythonImportsCheck = builder.importsCheck;
        pythonRelaxDeps = builder.relaxDeps;
      };
    })
  ];
}
