{
  bombon,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    (lib.modules.importApply ./builder.nix {
      name = "rust";
      passthruVendoredSbom = _: drv: bombon.passthruVendoredSbom.rust drv { inherit pkgs; };
      imports = rust/options.nix;
      mkDerivation = pkgs.rustPlatform.buildRustPackage;
      attrs = builder: finalAttrs: previousAttrs: {
        inherit (builder)
          cargoHash
          cargoBuildFlags
          ;
      };
    })
  ];

}
