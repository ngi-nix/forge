{
  bombon,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    (lib.modules.importApply ./builder.nix {
      name = "go";
      passthruVendoredSbom = _: drv: bombon.passthruVendoredSbom.go drv { inherit pkgs; };
      imports = go/options.nix;
      mkDerivation = pkgs.buildGoModule;
      attrs = builder: finalAttrs: previousAttrs: {
        inherit (builder)
          vendorHash
          modRoot
          subPackages
          ldflags
          tags
          proxyVendor
          ;
      };
    })
  ];
}
