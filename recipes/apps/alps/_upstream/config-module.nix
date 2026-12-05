# Configuration of alps, as a module that maps the options to the file that alps
# reads with `-config`.
#
# See <https://git.sr.ht/~migadu/alps/tree/main/item/docs/CONFIGURATION.md>.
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
        server.addr = mkOption {
          type = types.str;
          default = ":1323";
          description = "Address that the web server listens on.";
        };

        provider = {
          type = mkOption {
            type = types.enum [ "imap" ];
            default = "imap";
            description = "Type of the mail provider.";
          };

          imap.server = mkOption {
            type = types.str;
            description = "URL of the IMAP server, for example `imaps://mail.example.com:993`.";
          };
        };

        smtp.server = mkOption {
          type = types.str;
          description = "URL of the SMTP server, for example `smtps://mail.example.com:465`.";
        };
      };
    };
    default = { };
    description = "Configuration of alps.";
  };

  config.portable.files."config.toml".source = format.generate "config.toml" config.settings;
}
