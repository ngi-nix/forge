# Command line of `cdxgen`, in a module that is not specific to a module class.
#
# This module is not in Nixpkgs. It has the format of the modules of packages
# in Nixpkgs, for example `modules/generic/pkgs/by-name/li/litellm/commands/litellm.nix`.
# Thus, it can move to `modules/generic/pkgs/by-name/cd/cdxgen/commands/cdxgen.nix`.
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
      description = "The cdxgen package to use.";
      type = types.package;
    };

    server = mkOption {
      type = types.bool;
      default = false;
      description = "Run cdxgen as a server.";
    };

    host = mkOption {
      type = types.str;
      default = "127.0.0.1";
      example = "0.0.0.0";
      description = "Address that the server listens on.";
    };

    port = mkOption {
      type = types.port;
      default = 9090;
      description = "Port that the server listens on.";
    };
  };

  config = {
    portable.executable = getExe config.package;

    portable.flagFormat = flag: {
      option = "--${flag}";
      explicitBool = false;
      sep = null;
    };

    portable.flags = lib.mkIf config.server {
      server = true;
      server-host = config.host;
      server-port = config.port;
    };
  };
}
