{
  name,
  config,
  app,
  forge-inputs,
  forge-lib,
  pkgs,

  lib,
  ...
}:
{
  imports = [ ./endpoints.nix ];

  options = {
    name = lib.mkOption {
      internal = true;
      readOnly = true;
      # Used in names of systemd units, containers, volumes and in paths.
      type = lib.types.strMatching "^(‹name›|[a-zA-Z0-9-]+)$";
      default = name;
      description = "Name of service component. Only letters, numbers and hyphens are allowed.";
    };

    process = lib.mkOption {
      type = lib.types.submodule (
        lib.modules.importApply ./components/process.nix {
          inherit app forge-inputs pkgs;
          component = config;
        }
      );
      description = "Process configuration.";
    };

    secrets = lib.mkOption {
      type = lib.types.attrsOf (
        forge-lib.contracts.secret.type {
          specialArgs = {
            inherit pkgs;
            componentName = config.name;
          };
        }
      );
      default = { };
      description = ''
        Secrets of the service, requested with the `secret` contract.

        Each secret is a file in the `$CREDENTIALS_DIRECTORY` directory, named after the secret
        (see `result.path`). On NixOS runtime, the secret is loaded with systemd's `LoadCredential`.

        Names of secrets can contain only letters, digits, `_`, `.` and `-`, and can't start with `.`.
      '';
      example = lib.literalExpression ''
        {
          secret-key.request = {
            value = "insecure-default-key-change-in-production";
            description = "Secret key for signing session cookies.";
            environment = "SECRET_KEY";
          };
        }
      '';
    };

    certificate = lib.mkOption {
      type = lib.types.nullOr (
        forge-lib.contracts.certificate.type {
          specialArgs = {
            inherit pkgs;
            componentName = config.name;
          };
        }
      );
      default = null;
      description = ''
        TLS certificate of the app domain, requested with the `certificate` contract.

        The certificate and its key are the `tls.crt` and `tls.key` files in the
        `$CREDENTIALS_DIRECTORY` directory (see `result.certFile` and `result.keyFile`).
        NixOS deployments get a Let's Encrypt certificate of the app domain, other
        runtimes a self-signed certificate for `localhost`.
      '';
      example = lib.literalExpression ''
        {
          request.certFileEnvironment = "TLS_CERT_FILE";
          request.keyFileEnvironment = "TLS_KEY_FILE";
        }
      '';
    };

    defaultCredentials = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      internal = true;
      readOnly = true;
      default =
        let
          secrets = lib.mapAttrs (_: secret: secret.result.defaultFile) config.secrets;
          certificate = lib.optionalAttrs (config.certificate != null) (
            let
              inherit (config.certificate) result;
            in
            {
              ${result.certName} = "${result.defaultDir}/${result.certName}";
              ${result.keyName} = "${result.defaultDir}/${result.keyName}";
            }
          );
          clashing = lib.intersectLists (lib.attrNames secrets) (lib.attrNames certificate);
        in
        lib.throwIf (clashing != [ ])
          "The service component `${config.name}` has secrets named like the certificate files: ${lib.concatStringsSep ", " clashing}."
          (secrets // certificate);
      defaultText = lib.literalMD "default files of the secrets and of the certificate";
      description = ''
        Insecure default files of the credentials (secrets and certificate), by
        their names in `$CREDENTIALS_DIRECTORY`.
      '';
    };

    defaultSecretsDir = lib.mkOption {
      type = lib.types.package;
      internal = true;
      readOnly = true;
      default = pkgs.linkFarm "${config.name}-default-secrets" config.defaultCredentials;
      defaultText = lib.literalMD "directory with the default values of the secrets and of the certificate";
      description = ''
        Directory with the insecure default values of the secrets and of the
        certificate, as files named after them. Used as `$CREDENTIALS_DIRECTORY`
        where the default values are used (e.g. in tests).
      '';
    };

    healthcheck = lib.mkOption {
      type = lib.types.submodule ./components/healthcheck.nix;
      default = { };
      description = "Health check configuration.";
    };

    dependsOn = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        List of service components that need to be started before this one.
      '';
      example = lib.literalExpression ''
        [ "foobar-server" ]
      '';
    };
  };
}
