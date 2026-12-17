# Process of a service component.
{
  app,
  component,
  forge-inputs,
  forge-lib,
  pkgs,
}:
{ lib, ... }:
{
  imports = [
    (lib.modules.importApply (forge-inputs.nixpkgs + "/lib/services/config-data.nix") {
      inherit pkgs;
    })
    (lib.modules.importApply ./process/configData.nix {
      inherit
        app
        component
        forge-lib
        pkgs
        ;
    })
  ];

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
      apply =
        self: if self != null then pkgs.writeShellScript "${component.name}-pre-start" self else null;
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
      default = "/var/lib/${component.name}";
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
