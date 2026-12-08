{
  name,
  config,
  app,
  forge-inputs,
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
        lib.types.submoduleWith {
          specialArgs = {
            inherit pkgs;
            componentName = config.name;
          };
          modules = [ ./components/secrets.nix ];
        }
      );
      default = { };
      description = ''
        Secrets of the service.

        Each secret is a file in the `$CREDENTIALS_DIRECTORY` directory, named after the secret.
        On NixOS runtime, the secret is loaded with systemd's `LoadCredential`.

        Names of secrets can contain only letters, digits, `_`, `.` and `-`, and can't start with `.`.
      '';
      example = lib.literalExpression ''
        {
          secret-key = {
            value = "insecure-default-key-change-in-production";
            description = "Secret key for signing session cookies.";
            environment = "SECRET_KEY";
          };
        }
      '';
    };

    defaultSecretsDir = lib.mkOption {
      type = lib.types.package;
      internal = true;
      readOnly = true;
      default = pkgs.linkFarm "${config.name}-default-secrets" (
        lib.mapAttrs (_: secret: secret.defaultFile) config.secrets
      );
      defaultText = lib.literalMD "directory with the default values of the secrets";
      description = ''
        Directory with the insecure default values of the secrets, as files named
        after the secrets. Used as `$CREDENTIALS_DIRECTORY` where the default values
        are used (e.g. in tests).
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

  # URL of the app served by the reverse proxy, for components which need their
  # public URL. The NixOS runtime sets the deployment domain.
  config.process.environment = lib.mkIf app.services.reverseProxy.enable {
    REVERSE_PROXY_URL = "https://localhost:${toString app.services.reverseProxy.endpoint.forwardedPort}";
  };
}
