# Process of a service component.
{
  app,
  component,
  forge-inputs,
  pkgs,
}:
{ lib, ... }:
let
  module-schema = import (forge-inputs.module-schema + "/lib/module-schema.nix") { inherit lib; };

  usage = import ../../../../../lib/usage.nix { inherit lib; };

  configFiles = import ../../../../../upstream/pkgs/pkgs-lib/config-files.nix {
    inherit lib;
    pkgs = pkgs // {
      generatedFiles = import ../../../../../upstream/pkgs/pkgs-lib/generated-files.nix {
        inherit lib pkgs;
      };
    };
  };
in
{
  imports = [
    (lib.modules.importApply (forge-inputs.nixpkgs + "/lib/services/config-data.nix") {
      inherit pkgs;
    })
    (lib.modules.importApply ./process/config-data.nix { inherit app component pkgs; })
    (lib.modules.importApply ./process/environment.nix app)
    (lib.modules.importApply ./process/command-module.nix { inherit app; })
    (lib.modules.importApply ./process/config-module.nix { inherit module-schema configFiles; })
    ./process/config-files.nix
    ./process/references.nix
    (
      { config, ... }:
      {
        options.argvValue = lib.mkOption {
          internal = true;
          readOnly = true;
          type = lib.types.nullOr (lib.types.attrsOf lib.types.anything);
          default =
            let
              parsed = usage.parseCommandLine config.usageSpec.cmd config.argv;
            in
            if config.usageSpec == null then
              null
            else
              lib.throwIf (parsed.errors != [ ])
                "${component.name}: `process.usageSpec` does not accept `process.argv`: ${lib.concatStringsSep ", " parsed.errors}"
                parsed.value;
          description = ''
            Value of `argv` for `usageSpec`, in the format of
            `forge/lib/usage.nix`. The form of the command line
            gets its value from this option.
          '';
        };
      }
    )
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
      description = ''
        Default arguments of the main program. If the runner of the
        service gets arguments, these arguments replace `argv`. In
        these arguments, the runner replaces `$XDG_CONFIG_HOME` and
        `''${XDG_CONFIG_HOME}` with the directory of the configuration
        files.
      '';
      example = [
        "--config"
        "service.toml"
      ];
    };

    usageSpec = lib.mkOption {
      type = lib.types.nullOr (lib.types.attrsOf lib.types.anything);
      default = null;
      description = ''
        Specification of the command line of `command`, in the JSON
        format of the `usage` tool (`usage generate json`).

        A user interface uses it to show fields for the arguments of
        `command`. Then `argv` must not refer to the variables of app
        parameters, because arguments of a user replace `argv`.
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
