# A secret of a service component.
{
  name,
  config,
  lib,
  pkgs,
  # Name of the service component of the secret.
  componentName,
  ...
}:
{
  options = {
    # The name of a systemd credential and of a file in the
    # `$CREDENTIALS_DIRECTORY` directory.
    name = lib.mkOption {
      # A Nix identifier, so NixOS option name of secret needs no quoting. Hence
      # also not `.` or `..`, which are not file names.
      type = lib.types.strMatching "[A-Za-z_][A-Za-z0-9_-]*";
      default = name;
      description = "Name of the secret. Only letters, digits, `_` and `-` are allowed, and it must start with a letter or `_`.";
      readOnly = true;
      internal = true;
    };

    value = lib.mkOption {
      type = lib.types.singleLineStr;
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

    generatorScript = lib.mkOption {
      type = lib.types.package;
      internal = true;
      readOnly = true;
      default = pkgs.writeShellScript "${componentName}-${config.name}-generate" config.generator;
      defaultText = lib.literalMD "script running `generator`";
      description = "Script which prints a new random value of the secret.";
    };

    defaultFile = lib.mkOption {
      type = lib.types.package;
      internal = true;
      readOnly = true;
      default = pkgs.writeText "${componentName}-${config.name}" config.value;
      defaultText = lib.literalMD "Nix store file with the `value`";
      description = "Nix store file with the default value of the secret.";
    };
  };
}
