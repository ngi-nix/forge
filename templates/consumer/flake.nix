{
  description = "NGI Forge consumer";

  nixConfig = {
    extra-substituters = [ "https://ngi-forge.cachix.org" ];
    extra-trusted-public-keys = [
      "ngi-forge.cachix.org-1:PK0qK+LhWt4GQVpUtPapyXWxJSM1GhtmPW6CRCoygz0="
    ];
  };

  inputs = {
    ngi-forge.url = "github:ngi-nix/forge";
  };

  outputs =
    inputs@{ self, ... }:
    inputs.ngi-forge.inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" ];
      imports = [ inputs.ngi-forge.flakeModules.default ];

      # Uncomment this to enable debug attributes of this flake.
      # https://flake.parts/options/flake-parts.html?highlight=debug#opt-debug
      # debug = true;

      perSystem =
        { config, pkgs, ... }:
        {
          # nix fmt
          formatter = pkgs.nixfmt-tree;

          forge = {
            # NOTE: update the repository url to your forge. e.g. "github:username/forge-repo"
            repositoryUrl = "github:ngi-nix/forge";
            imports = [ (inputs.ngi-forge.inputs.import-tree ./recipes) ];
            apps.himalaya.enable = true;
            apps.offen.enable = true;
            pkgs.himalaya.enable = true;

            # Uncomment this to enable unfree packages.
            #allowUnfree = true;
          };
        };

      # NixOS system configuration
      flake.nixosConfigurations.offen = inputs.ngi-forge.inputs.nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          # Boot configuration.
          # Low priorities let the image variants of `system.build.images` replace these values.
          (
            { lib, ... }:
            {
              fileSystems."/" = lib.mkDefault {
                device = "/dev/disk/by-label/nixos";
                fsType = "ext4";
              };
              # Priority 1100 is between `lib.mkDefault` (1000) and the option default (1500).
              boot.loader.grub.device = lib.mkOverride 1100 "/dev/sda";
            }
          )
          # Reverse proxy (HTTPS with Let's Encrypt certificate)
          # See: https://ngi.nixos.org/docs/manuals/user/deployment.html#reverse-proxy
          {
            # TODO: Replace with the domain of the app, pointing to the machine
            forge.apps.offen.reverseProxy.domain = "offen.example.org";
            security.acme.acceptTerms = true;
            # security.acme.defaults.email = "admin@example.org";
          }
          # Application module. See: recipes/apps/offen/recipe.nix
          self.packages.x86_64-linux.apps.offen.nixosModules.default
          # The application secrets are generated on the first start of the machine.
          # To manage them yourself (e.g. with agenix or sops-nix), see
          # https://ngi.nixos.org/docs/manuals/user/deployment.html#application-secrets
        ];
      };
    };
}
