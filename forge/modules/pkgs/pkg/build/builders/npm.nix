{
  lib,
  pkgs,
  ...
}:
{
  imports = [
    (lib.modules.importApply ./builder.nix {
      name = "npm";
      imports = npm/options.nix;
      mkDerivation = pkgs.buildNpmPackage;
      attrs = builder: finalAttrs: previousAttrs: {
        nativeBuildInputs = previousAttrs.nativeBuildInputs or [ ] ++ [
          builder.nodejs
        ];
        inherit (builder)
          dontNpmBuild
          nodejs
          npmDepsHash
          npmFlags
          npmInstallFlags
          ;
      };
    })
  ];
}
