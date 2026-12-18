# Contracts between recipes and runtimes.
#
# A recipe requests a functionality (e.g. a secret) by setting the `request`
# options of a contract. Each runtime (container, NixOS VM, NixOS test, NixOS
# deployment) provides it, and recipes read what they get in the read-only
# `result` options.
#
# See `contracts-design.md`.
{ lib }:
let
  # Contract with the `request` and `result` modules. Arguments of the modules:
  #
  # - `request` module: `specialArgs` given to `type`.
  # - `result` module: `specialArgs` given to `type`, `request` (config of the
  #   request) and `instanceName` (attribute name of the contract instance).
  mkContract =
    {
      name,
      description,
      request,
      result,
    }:
    {
      inherit name description;

      # Type of a contract instance, `{ request, result }`.
      type =
        {
          specialArgs ? { },
        }:
        lib.types.submoduleWith {
          inherit specialArgs;
          modules = [
            (
              { config, name, ... }:
              {
                options = {
                  request = lib.mkOption {
                    type = lib.types.submoduleWith {
                      inherit specialArgs;
                      modules = [ request ];
                    };
                    description = "Request of the ${description}, set by the recipe.";
                  };

                  result = lib.mkOption {
                    # Set only by forge, recipes read it.
                    readOnly = true;
                    type = lib.types.submoduleWith {
                      specialArgs = specialArgs // {
                        inherit (config) request;
                        instanceName = name;
                      };
                      modules = [ result ];
                    };
                    default = { };
                    defaultText = lib.literalMD "provided by forge";
                    description = "Result of the ${description}, provided by forge. Read-only.";
                  };
                };
              }
            )
          ];
        };
    };
in
{
  inherit mkContract;

  secret = import ./contracts/secret.nix { inherit lib mkContract; };

  database = import ./contracts/database.nix { inherit lib mkContract; };

  certificate = import ./contracts/certificate.nix { inherit lib mkContract; };

  proxy = import ./contracts/proxy.nix { inherit lib mkContract; };
}
