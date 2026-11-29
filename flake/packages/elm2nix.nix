{
  haskell,
  haskellPackages,
  forge-inputs,
}:

let
  hlib = haskell.lib;

  hpkgs = haskellPackages.override {
    overrides = self: super: {
      json-parser = hlib.doJailbreak (
        self.callPackage "${forge-inputs.elm2nix}/nix/generated/json-parser.nix" { }
      );
      json-codec = hlib.doJailbreak (
        self.callPackage "${forge-inputs.elm2nix}/nix/generated/json-codec.nix" { }
      );
      elm2nix = hlib.doJailbreak (
        self.callPackage "${forge-inputs.elm2nix}/nix/generated/elm2nix.nix" { }
      );
    };
  };
in
hpkgs.elm2nix
