{
  config,
  lib,
  name,
  specialArgs,
  ...
}:
{
  options = {
    # This internal option allows us to share this exact same logic
    # between apps and packages by dynamically accessing `specialArgs.forgeOptions.${config.recipeType}`
    recipeType = lib.mkOption {
      type = lib.types.enum [
        "apps"
        "pkgs"
      ];
      internal = true;
      description = "Type of the recipe, to distinguish apps and packages in metadata resolution.";
    };

    recipePath = lib.mkOption {
      type = lib.types.str;
      default =
        let
          locs = map (
            def: builtins.unsafeGetAttrPos name def.value
          ) specialArgs.forgeOptions.${config.recipeType}.definitionsWithLocations;
          validLocs = lib.filter (loc: loc != null) locs;
          # An app or package can have multiple files defining attributes (e.g. `screenshots.nix`),
          # but prioritize `recipe.nix` if present
          recipeLocs = lib.filter (loc: lib.baseNameOf loc.file == "recipe.nix") validLocs;
          absPath =
            if recipeLocs != [ ] then
              (lib.head recipeLocs).file
            else if validLocs != [ ] then
              (lib.head validLocs).file
            else
              "";
        in
        if absPath == "" then
          ""
        else
          let
            match = lib.match "^/nix/store/[a-z0-9]+-[^/]+/(.*)$" absPath;
          in
          if match != null then lib.head match else absPath;
      internal = true;
      description = "Relative file path pointing to the recipe definition.";
    };
  };
}
