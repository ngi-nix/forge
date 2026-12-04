{
  description = "NGI Forge cross-compiling to riscv64-unknown-linux-gnu";
  inputs.ngi-forge.url = "../../..";
  outputs =
    inputs:
    inputs.ngi-forge.inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" ];
      imports = [ inputs.ngi-forge.flakeModules.default ];
      perSystem =
        { config, pkgs, ... }:
        {
          formatter = pkgs.nixfmt-tree;
          forge = {
            enable = true;
            repositoryUrl = "github:ngi-nix/forge";
            crossSystem = {
              config = "riscv64-unknown-linux-gnu";
            };
            #allowUnfree = true;
          };
        };
    };
}
