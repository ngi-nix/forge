# Command line of `garage server`, in a module that is not specific to a module
# class.
#
# This module is not in Nixpkgs. It has the format of the modules of packages
# in Nixpkgs, for example `modules/generic/pkgs/by-name/li/litellm/commands/litellm.nix`.
# Thus, it can move to `modules/generic/pkgs/by-name/ga/garage/commands/garage.nix`.
#
# See <https://garagehq.deuxfleurs.fr/documentation/reference-manual/configuration/>.
{
  lib,
  config,
  ...
}:
let
  inherit (lib)
    getExe
    mkOption
    types
    ;
in
{
  imports = [
    (lib.modules.importApply ../../../../../forge/upstream/lib/modules/generic/command-line.nix {
      prefix = [ "portable" ];
    })
  ];

  options = {
    package = mkOption {
      description = "The Garage package to use.";
      type = types.package;
    };

    singleNode = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Run a cluster of one node, and make its layout automatically. Requires
        `replication_factor = 1` in the configuration file.
      '';
    };

    defaultAccessKey = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Make an S3 API key from the environment variables
        `GARAGE_DEFAULT_ACCESS_KEY` and `GARAGE_DEFAULT_SECRET_KEY`. Requires
        `singleNode`.
      '';
    };

    defaultBucket = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Make a bucket with the name in the environment variable
        `GARAGE_DEFAULT_BUCKET`, and give the default key access to it.
        Requires `singleNode`, and also makes the default key.
      '';
    };
  };

  config = {
    portable.executable = getExe config.package;
    portable.argv = [ "server" ];

    portable.flagFormat = flag: {
      option = "--${flag}";
      explicitBool = false;
      sep = null;
    };

    portable.flags = {
      single-node = config.singleNode;
      default-access-key = config.defaultAccessKey;
      default-bucket = config.defaultBucket;
    };
  };
}
