{
  name,
  config,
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
      type = lib.types.submoduleWith {
        modules = [
          (lib.modules.importApply (forge-inputs.nixpkgs + "/lib/services/config-data.nix") {
            inherit pkgs;
          })
          # Secrets in configuration files, added to the `configData` entries.
          {
            options.configData = lib.mkOption {
              type = lib.types.lazyAttrsOf (
                lib.types.submodule {
                  options.secrets = lib.mkOption {
                    type = lib.types.listOf lib.types.str;
                    default = [ ];
                    description = ''
                      Names of service secrets to put into the file. Each `__<secret-name>__`
                      placeholder in the file is replaced with the secret.

                      The file is copied instead of linked, readable only by the service,
                      and placeholders are replaced before each start of the service.
                    '';
                    example = [ "access-token" ];
                  };
                }
              );
            };
          }
          {
            options = {
              command = lib.mkOption {
                type = lib.types.either lib.types.package lib.types.str;
                description = ''
                  Main command used to launch the service.

                  Can be a package (e.g. `pkgs.hello`) or an explicit binary path.
                '';
                example = lib.literalExpression ''"''${pkgs.hello}/bin/hello"'';
              };

              argv = lib.mkOption {
                type = lib.types.listOf lib.types.singleLineStr;
                default = [ ];
                description = "List of arguments that will be passed to the main program.";
                example = [
                  "--config"
                  "service.toml"
                ];
              };

              environment = lib.mkOption {
                type = lib.types.attrsOf (lib.types.coercedTo lib.types.int toString lib.types.str);
                default = { };
                description = ''
                  Environment variables passed to the service.

                  Integers are converted to strings, for example
                  `PORT = app.parameters.port`.
                '';
                example = lib.literalExpression ''
                  {
                    DEBUG = "1";
                    LOG_LEVEL = "info";
                    PORT = 8080;
                  }
                '';
              };

              preStart = lib.mkOption {
                description = ''
                  Script to run before each start of this service.

                  Runs before every start attempt, including restarts.
                  If the script exits with a non-zero status, the service
                  is considered failed and the restart policy applies.

                  Set to `null` to disable.
                '';
                type = lib.types.nullOr lib.types.str;
                default = null;
                apply = self: if self != null then pkgs.writeShellScript "${name}-pre-start" self else null;
                example = ''
                  # bash
                  echo "Running DB migration ..."
                  program-manage makemigrations && program-manage migrate
                '';
              };

              user = lib.mkOption {
                type = lib.types.enum [
                  "root"
                  "prefer-dynamic"
                  "non-privileged"
                ];
                default = "prefer-dynamic";
                description = ''
                  User account under which the service runs.

                  - `root`: service runs as root. A non-privileged user and group named
                    after the service are also created for services that start as root
                    and then drop privileges.

                  - `prefer-dynamic`: on NixOS runtime , uses `DynamicUser` - no physical
                    user or group account is created. On container runtime, uses a
                    non-privileged user named after the service.

                  - `non-privileged`: service always runs as a non-privileged user named
                    after the service.
                '';
              };

              stateDir = lib.mkOption {
                type = lib.types.strMatching "^/var/lib/[^/].*$";
                default = "/var/lib/${config.name}";
                description = ''
                  Path to the service state directory.

                  Must be located in `/var/lib/`.
                '';
                example = "/var/lib/myservice";
              };

              packages = lib.mkOption {
                type = lib.types.listOf lib.types.package;
                default = [ ];
                description = ''
                  Additional packages available for the service.
                '';
                example = lib.literalExpression "[ pkgs.rsync pkgs.jq ]";
              };
            };
          }
        ];
      };
      description = "Process configuration.";
    };

    secrets = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submoduleWith {
          specialArgs = {
            inherit pkgs;
            componentName = config.name;
          };
          modules = [ ./secret.nix ];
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
      type = lib.types.submodule ./healthcheck.nix;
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
