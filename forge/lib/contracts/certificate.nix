# TLS certificate of the app domain, for a service component.
#
# The certificate and its key are files in the `$CREDENTIALS_DIRECTORY`
# directory, like secrets (see `forge/lib/contracts/secret.nix`). Providers:
#
# - NixOS deployment: Let's Encrypt certificate of the app domain
#   (`forge.apps.<app>.domain`), shared with the reverse proxy
#   (`services/tls/acme.nix`, `runtimes/nixos/modules/secrets.nix`).
# - Container: self-signed certificate for `localhost`, generated into a
#   volume, or the default one (`runtimes/container.nix`).
# - NixOS VM and tests: the default self-signed certificate for `localhost`.
{ lib, mkContract }:
mkContract {
  name = "certificate";
  description = "TLS certificate";

  request = {
    options = {
      certFileEnvironment = lib.mkOption {
        type = lib.types.nullOr (lib.types.strMatching "[A-Za-z_][A-Za-z0-9_]*");
        default = null;
        description = "Name of the environment variable which gets the path to the certificate file.";
        example = "TLS_CERT_FILE";
      };

      keyFileEnvironment = lib.mkOption {
        type = lib.types.nullOr (lib.types.strMatching "[A-Za-z_][A-Za-z0-9_]*");
        default = null;
        description = "Name of the environment variable which gets the path to the key file.";
        example = "TLS_KEY_FILE";
      };
    };
  };

  result =
    {
      config,
      pkgs,
      componentName,
      ...
    }:
    let
      # Shell code which writes a new self-signed certificate for `localhost`
      # and the component host name into the directory `dir`.
      generate = dir: ''
        ${pkgs.openssl}/bin/openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 \
          -nodes -days 3650 -subj /CN=localhost \
          -addext "subjectAltName=DNS:localhost,DNS:${componentName}" \
          -keyout ${dir}/${config.keyName} -out ${dir}/${config.certName} 2>/dev/null
      '';
    in
    {
      options = {
        certName = lib.mkOption {
          type = lib.types.str;
          internal = true;
          readOnly = true;
          default = "tls.crt";
          description = "Name of the certificate file in `$CREDENTIALS_DIRECTORY`.";
        };

        keyName = lib.mkOption {
          type = lib.types.str;
          internal = true;
          readOnly = true;
          default = "tls.key";
          description = "Name of the key file in `$CREDENTIALS_DIRECTORY`.";
        };

        certFile = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = "$CREDENTIALS_DIRECTORY/${config.certName}";
          defaultText = lib.literalExpression ''"$CREDENTIALS_DIRECTORY/tls.crt"'';
          description = ''
            Path to the certificate file, with the full chain, for the shell commands
            of the service (e.g. `process.preStart`).
          '';
        };

        keyFile = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = "$CREDENTIALS_DIRECTORY/${config.keyName}";
          defaultText = lib.literalExpression ''"$CREDENTIALS_DIRECTORY/tls.key"'';
          description = ''
            Path to the key file, for the shell commands of the service
            (e.g. `process.preStart`).
          '';
        };

        defaultDir = lib.mkOption {
          type = lib.types.package;
          internal = true;
          readOnly = true;
          default = pkgs.runCommandLocal "${componentName}-default-certificate" { } ''
            mkdir $out
            ${generate "$out"}
          '';
          defaultText = lib.literalMD "directory with a self-signed certificate in the Nix store";
          description = ''
            Directory with the insecure default certificate and key, self-signed
            for `localhost`. The key is stored in the Nix store.
          '';
        };

        generateScript = lib.mkOption {
          type = lib.types.package;
          internal = true;
          readOnly = true;
          default = pkgs.writeShellScript "${componentName}-generate-certificate" ''
            set -e
            umask 077
            mkdir -p "$1"
            if [ ! -s "$1/${config.certName}" ] || [ ! -s "$1/${config.keyName}" ]; then
              echo "Generating self-signed certificate in $1"
              ${generate ''"$1"''}
            fi
          '';
          defaultText = lib.literalMD "script which generates a self-signed certificate";
          description = ''
            Script which generates a self-signed certificate into the directory
            given as its argument, if it doesn't exist yet.
          '';
        };
      };
    };
}
