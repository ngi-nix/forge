# Configuration of Garage, as a module that maps the options to the file that
# Garage reads with `-c` or `GARAGE_CONFIG_FILE`.
#
# See <https://garagehq.deuxfleurs.fr/documentation/reference-manual/configuration/>.
# Non-module dependencies. `pkgs.configFiles` gives them.
{ formats }:

{ config, lib, ... }:
let
  inherit (lib) mkOption types;

  format = formats.toml { };
in
{
  options.settings = mkOption {
    type = types.submodule {
      freeformType = format.type;
      options = {
        metadata_dir = mkOption {
          type = types.str;
          description = "Directory of the metadata of the node.";
        };

        data_dir = mkOption {
          type = types.str;
          description = "Directory of the data blocks of the node.";
        };

        db_engine = mkOption {
          type = types.enum [
            "lmdb"
            "sqlite"
            "fjall"
          ];
          default = "lmdb";
          description = "Database engine of the metadata.";
        };

        metadata_fsync = mkOption {
          type = types.bool;
          default = false;
          description = "Synchronize the metadata to the disk after each write.";
        };

        data_fsync = mkOption {
          type = types.bool;
          default = false;
          description = "Synchronize each data block to the disk after the write.";
        };

        replication_factor = mkOption {
          type = types.ints.positive;
          description = "Number of copies of each object in the cluster.";
        };

        rpc_bind_addr = mkOption {
          type = types.str;
          description = "Address that the RPC of the cluster listens on.";
        };

        rpc_secret = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = ''
            Secret of the cluster, as 64 hexadecimal characters. All nodes of
            the cluster must have the same secret. If null, Garage reads the
            secret from `rpc_secret_file` or from `GARAGE_RPC_SECRET`.
          '';
        };

        s3_api = {
          api_bind_addr = mkOption {
            type = types.str;
            description = "Address that the S3 API listens on.";
          };

          s3_region = mkOption {
            type = types.str;
            default = "garage";
            description = "Region name that the S3 API gives to clients.";
          };
        };

        admin.api_bind_addr = mkOption {
          type = types.str;
          description = "Address that the admin API and the metrics listen on.";
        };
      };
    };
    default = { };
    description = "Configuration of Garage.";
  };

  config.portable.files."garage.toml".source = format.generate "garage.toml" (
    lib.filterAttrs (name: value: name != "rpc_secret" || value != null) config.settings
  );
}
