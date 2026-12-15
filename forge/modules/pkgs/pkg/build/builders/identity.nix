{
  config,
  forge-inputs,
  lib,
  ...
}:
{
  imports = [
    (lib.modules.importApply ./builder.nix {
      name = "identity";
      imports = identity/options.nix;
      mkDerivation =
        mk:
        # Call `mk` twice to expose `finalPackage` like any other builder.
        let
          packageAttrs = mk { };
          finalAttrs = packageAttrs // {
            finalPackage = packageAttrs.derivation;
          };
        in
        (mk finalAttrs).derivation;
      attrs =
        builder: finalAttrs: previousAttrs:
        let
          # Merge the `passthru` from the underlying derivation
          # and the `passthru` built by the module of the package.
          # Avoids for instance to have `test.script` silently ignored
          # because `passthru.test` was missing.
          passthru = (builder.derivation.passthru or { }) // previousAttrs.passthru;
        in
        {
          derivation =
            builder.derivation
            // passthru
            // {
              inherit passthru;
              shellHook =
                builder.derivation.shellHook or ""
                + ''
                  echo "ngi-forge: '${builder.derivation.pname}' is available at version '${builder.derivation.version}'."
                ''
                + lib.optionalString config.build.debug ''
                  source ${forge-inputs.nix-utils}/nix-develop-interactive.bash
                '';
              forge = passthru.forge;
            };
        };
      parentImports = [
        (
          {
            config,
            lib,
            ...
          }:
          {
            config =
              let
                builder = config.build.builders.identity;
                drv = builder.derivation;
              in
              lib.mkIf builder.enable {
                homePage = drv.meta.homepage;
                description = lib.mkDefault (lib.removeSuffix "." drv.meta.description + ".");
                inherit (drv) version;
                inherit (drv.meta)
                  license
                  ;
                mainProgram = lib.mkDefault (drv.meta.mainProgram or "");
                _recipeType = "pkgs";
                broken = lib.mkDefault drv.meta.broken;
                unfree = lib.mkDefault drv.meta.unfree;
              };
          }
        )
      ];
    })
  ];
}
