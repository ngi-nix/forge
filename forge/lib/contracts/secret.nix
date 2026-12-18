# Secret of a service component.
#
# Providers:
#
# - NixOS deployment: file set by a secrets manager (e.g. agenix or sops-nix)
#   or generated on first boot (`runtimes/nixos/modules/secrets.nix`).
# - Container: generated into a volume, or the default value
#   (`runtimes/container.nix`).
# - NixOS VM and tests: the default value.
#
# All runtimes put the secret into the `$CREDENTIALS_DIRECTORY` directory.
{ lib, mkContract }:
mkContract {
  name = "secret";
  description = "secret";

  request =
    { pkgs, ... }:
    {
      options = {
        value = lib.mkOption {
          type = lib.types.str;
          description = ''
            Insecure default value of the secret.

            The value is stored in the Nix store. It is used in containers, in the NixOS VM
            and in tests. NixOS deployments generate a random value instead (see `generator`).
          '';
          example = "insecure-default-key-change-in-production";
        };

        description = lib.mkOption {
          type = lib.types.str;
          description = "Description of the secret.";
          example = "Application admin password.";
        };

        environment = lib.mkOption {
          type = lib.types.nullOr (lib.types.strMatching "[A-Za-z_][A-Za-z0-9_]*");
          default = null;
          description = ''
            Name of the environment variable which gets the value of the secret.

            Set to `null` to only provide the secret as a file.
          '';
          example = "SECRET_KEY";
        };

        generator = lib.mkOption {
          type = lib.types.str;
          default = "${pkgs.openssl}/bin/openssl rand -hex 32";
          defaultText = lib.literalExpression ''"''${pkgs.openssl}/bin/openssl rand -hex 32"'';
          description = ''
            Command which prints a new random value of the secret. NixOS deployments
            run it on first boot, unless the secret is set by a secrets manager
            (e.g. agenix or sops-nix). Containers run it on first start, if they are
            set to generate their secrets.

            Change it if the application expects a specific format of the secret.
          '';
          example = lib.literalExpression ''"''${pkgs.openssl}/bin/openssl rand -base64 16"'';
        };
      };
    };

  result =
    {
      config,
      pkgs,
      request,
      instanceName,
      # Name of the service component of the secret.
      componentName,
      ...
    }:
    {
      options = {
        # The name of a systemd credential and of a file in the
        # `$CREDENTIALS_DIRECTORY` directory.
        name = lib.mkOption {
          # Not starting with `.`, so not `.` or `..`, which are not file names.
          type = lib.types.strMatching "[A-Za-z0-9_-][A-Za-z0-9_.-]*";
          default = instanceName;
          description = "Name of the secret. Only letters, digits, `_`, `.` and `-` are allowed, and it can't start with `.`.";
          readOnly = true;
          internal = true;
        };

        path = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = "$CREDENTIALS_DIRECTORY/${config.name}";
          defaultText = lib.literalExpression ''"$CREDENTIALS_DIRECTORY/<name>"'';
          description = ''
            Path to the file with the secret, for the shell commands of the service
            (e.g. `process.preStart`). `$CREDENTIALS_DIRECTORY` is set by all runtimes.
          '';
        };

        value = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = request.value;
          defaultText = lib.literalExpression "request.value";
          description = ''
            Insecure default value of the secret, used in containers, in the NixOS VM
            and in tests. Use it in the usage instructions and in the tests.
          '';
        };

        generateScript = lib.mkOption {
          type = lib.types.package;
          internal = true;
          readOnly = true;
          default = pkgs.writeShellScript "${componentName}-${config.name}-generate" request.generator;
          defaultText = lib.literalMD "script running `request.generator`";
          description = "Script which prints a new random value of the secret.";
        };

        defaultFile = lib.mkOption {
          type = lib.types.package;
          internal = true;
          readOnly = true;
          default = pkgs.writeText "${componentName}-${config.name}" request.value;
          defaultText = lib.literalMD "Nix store file with `request.value`";
          description = "Nix store file with the default value of the secret.";
        };
      };
    };
}
