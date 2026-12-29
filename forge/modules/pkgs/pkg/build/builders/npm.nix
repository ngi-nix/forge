{
  bombon,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    (lib.modules.importApply ./builder.nix {
      name = "npm";
      passthruVendoredSbom =
        builder: drv:
        if builder.vendoredSbom then bombon.passthruVendoredSbom.npm drv { inherit pkgs; } else drv;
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
