# Build the executable that starts a service component.
#
# The executable puts `process.configData` into `$XDG_CONFIG_HOME` (a new
# temporary directory if the variable is not set), runs
# `process.preStart` and then runs `process.command`.
#
# If `configOverrideDir` contains a file at the `path` of a `process.configData`
# item, the service gets that file instead of the file from the build.
#
# If the executable gets arguments, the service gets only these arguments, with
# `$XDG_CONFIG_HOME` and `${XDG_CONFIG_HOME}` replaced by the value of the
# variable. Thus, a user can give items of `process.argv` that refer to
# configuration files. Else, the service gets `process.argv`. The items of
# `process.argv` are double-quoted shell
# words. Thus, `$VAR` and `${VAR}` expand at service start and each item stays
# one argument. `$$` is a literal `$`. Other shell syntax has no special
# meaning.
{
  lib,
  pkgs,
  name,
  service,
  setup ? "",
  # Script which generates the secrets of the service, run one time before
  # `setup` (only with `supervise`). It is a separate script, so that it does not
  # change the environment of `setup`.
  generateSecrets ? "",
  # Set to `true` if no service manager controls the process, for example in a
  # container. The executable then runs `generateSecrets` and `setup` one time,
  # restarts the service after a failure and forwards termination signals to the
  # service. It also collects orphaned processes when it runs as PID 1.
  supervise ? false,
  configOverrideDir ? null,
}:
# Only the supervisor runs `generateSecrets`, it would be silently ignored otherwise.
assert lib.assertMsg (
  generateSecrets != "" -> supervise
) "mkServiceRunner ${name}: `generateSecrets` requires `supervise = true`.";
let
  inherit (service) process;
  inherit (process) command;

  esc = lib.escapeShellArg;

  # The variables of app parameters that `process.argv` refers to.
  flagVariables = lib.filter (
    variable:
    lib.any (
      argument: lib.hasInfix "\$${variable}" argument || lib.hasInfix "\${${variable}}" argument
    ) process.argv
  ) (lib.attrNames process.publicEnvironment);

  enabledConfigFiles = lib.filter (file: file.enable) (lib.attrValues process.configData);

  # `"${file.finalSource}"` copies a path value to the store. `toString` does not.
  linkConfigFile = file: ''
    source=${esc "${file.finalSource}"}
    ${lib.optionalString (configOverrideDir != null) ''
      override=${esc "${configOverrideDir}/${file.path}"}
      if [ -e "$override" ]; then source=$override; fi
    ''}
    echo ${esc "Config: ${file.path} -> "}"$source" >&2
    mkdir --parents "$XDG_CONFIG_HOME"/${esc (dirOf file.path)}
    ln --symbolic --force "$source" "$XDG_CONFIG_HOME"/${esc file.path}
  '';

  setupScript = pkgs.writeShellScript "${name}-setup" setup;

  generateSecretsScript = pkgs.writeShellScript "${name}-generate-secrets" generateSecrets;

  quoteArg =
    arg:
    ''"${lib.replaceStrings [ "\\" "\"" "`" "$(" "$$" ] [ "\\\\" "\\\"" "\\`" "\\$(" "\\$" ] arg}"'';

  # Use default secrets if `CREDENTIALS_DIRECTORY` is not set.
  # Fail if any secret can't be read, rather than start without it.
  exportSecrets = lib.optionalString (service.secrets != { }) ''
    : "''${CREDENTIALS_DIRECTORY:=${service.defaultSecretsDir}}"
    export CREDENTIALS_DIRECTORY
    for secret in ${lib.concatMapStringsSep " " esc (lib.attrNames service.secrets)}; do
      if [ ! -r "$CREDENTIALS_DIRECTORY/$secret" ]; then
        echo "${name}: cannot read secret $CREDENTIALS_DIRECTORY/$secret" >&2
        exit 1
      fi
    done
    ${lib.concatMapAttrsStringSep "\n" (
      secretName: secret:
      lib.optionalString (secret.environment != null) ''
        ${secret.environment}="$(< "$CREDENTIALS_DIRECTORY"/${esc secretName})" || exit 1
        export ${secret.environment}
      ''
    ) service.secrets}
  '';

  configFilesWithSecrets = lib.filter (file: file.secrets != [ ]) enabledConfigFiles;

  # Replace the linked file (from the build or from `configOverrideDir`) with a
  # copy readable only by the service, and replace
  # each `__<secret-name>__` in it with the secret. `replace-secret` reads each
  # secret from its file, so the secret is not in a command line.
  replaceConfigSecrets = file: ''
    install -m 600 "$(readlink "$XDG_CONFIG_HOME"/${esc file.path})" "$XDG_CONFIG_HOME"/${esc file.path} || exit 1
    ${lib.concatMapStrings (secret: ''
      ${pkgs.replace-secret}/bin/replace-secret ${esc "__${secret}__"} "$CREDENTIALS_DIRECTORY"/${esc secret} "$XDG_CONFIG_HOME"/${esc file.path} || exit 1
    '') file.secrets}
  '';

  # The text of the image label `usage`.
  helpText = (
    let
      section = title: lines: lib.optionalString (lines != [ ]) "\n${title}\n${lib.concatStrings lines}";

      describeVariable =
        name: variable:
        let
          details = lib.filter (detail: detail != null) [
            (lib.concatStringsSep " " (
              lib.filter (line: line != "") (map lib.trim (lib.splitString "\n" variable.description))
            ))
            (if variable.enum != null then "One of: ${lib.concatStringsSep ", " variable.enum}." else null)
            (
              if variable.value == null then
                null
              else if variable.value == "" then
                "Default: empty."
              else if lib.isBool variable.value then
                "Default: ${lib.boolToString variable.value}."
              else
                "Default: ${toString variable.value}."
            )
          ];
        in
        "  ${name}\n      ${lib.concatStringsSep " " details}\n";

      describeFile =
        file: "  ${file.path}${lib.optionalString (file.format != null) " (${file.format})"}\n";

      # A link to an upstream reference, as the last line of a section.
      describeReference = title: link: lib.optional (link != null) "  ${title}: ${link}\n";

      # The command line of `process.usageSpec`: the usage line of each
      # command, then its flags and arguments.
      describeCommand =
        command:
        let
          item =
            entry:
            "    ${entry.usage}\n${lib.optionalString (entry.help or null != null) "        ${entry.help}\n"}";
          visible = lib.filter (entry: !(entry.hide or false));
        in
        # The `usage` of a subcommand starts with its name.
        [
          "  ${
              lib.concatStringsSep " " (
                [ process.usageSpec.bin ]
                ++ lib.optionals (command.full_cmd or [ ] != [ ]) (lib.init command.full_cmd)
                ++ [ command.usage ]
              )
            }\n"
        ]
        ++ map item (visible (command.args or [ ]) ++ visible (command.flags or [ ]))
        ++ lib.concatMap describeCommand (
          lib.filter (command: !(command.hide or false)) (lib.attrValues (command.subcommands or { }))
        );
    in
    lib.concatStrings [
      "The arguments are given to the service. They replace the default arguments. $XDG_CONFIG_HOME in an argument is the directory of the configuration files:\n  ${lib.concatStringsSep " " process.argv}\n"
      (section "Environment variables:" (
        lib.mapAttrsToList describeVariable process.publicEnvironment
        ++ describeReference "Other variables of the service" process.references.environment
      ))
      (section
        (
          "Configuration files"
          + lib.optionalString (
            configOverrideDir != null
          ) " (mount a file at ${configOverrideDir}/<path> to replace it)"
          + ":"
        )
        (
          map describeFile enabledConfigFiles
          ++ describeReference "Settings of the files" process.references.configFile
        )
      )
      (section "Command line:" (
        lib.optionals (process.usageSpec != null) (describeCommand process.usageSpec.cmd)
        ++ describeReference "Other arguments of the service" process.references.commandLine
      ))
    ]
  );
  startScript = pkgs.writeShellScript "${name}-start" ''
    ${exportSecrets}
    ${lib.concatMapStrings replaceConfigSecrets configFilesWithSecrets}
    command=${esc (if lib.isDerivation command then lib.getExe command else command)}
    if [ "$#" -gt 0 ]; then
      args=()
      for arg in "$@"; do
        arg=''${arg//"\''${XDG_CONFIG_HOME}"/"$XDG_CONFIG_HOME"}
        args+=("''${arg//"\$XDG_CONFIG_HOME"/"$XDG_CONFIG_HOME"}")
      done
    else
      args=(${lib.concatMapStringsSep " " quoteArg process.argv})
    fi

    ${lib.optionalString (process.preStart != null) "${process.preStart} || exit"}
    echo "Running: $command ''${args[*]}" >&2
    exec "$command" "''${args[@]}"
  '';

  runSupervisor = ''
    child=
    stopping=

    kill_child() {
      kill -TERM "$child" 2>/dev/null || true
    }

    stop_child() {
      stopping=1
      if [ -n "$child" ]; then
        kill_child
      fi
    }
    trap stop_child TERM INT

    # Run the command in the background. The trap cannot run while a foreground
    # command executes.
    run() {
      "$@" &
      child=$!

      # A signal that came before `child` was set did not stop the command.
      if [ -n "$stopping" ]; then
        kill_child
      fi

      # A signal causes `wait` to return before the command stops. `kill -0`
      # is successful while the command runs. Thus, the loop waits again until
      # the command stops, and `status` is the exit status of the command.
      while
        wait "$child"
        status=$?
        kill -0 "$child" 2>/dev/null
      do :; done

      child=
      return "$status"
    }

    ${lib.optionalString (generateSecrets != "") ''
      run ${generateSecretsScript}
    ''}
    ${lib.optionalString (setup != "") ''
      run ${setupScript}
    ''}

    # Restart the service after each failure. The first `stopping` test
    # prevents a start after a signal that came during `setup` or `sleep`.
    # The second test prevents a restart of a service that the signal stopped.
    while [ -z "$stopping" ] && ! run ${startScript} "$@" && [ -z "$stopping" ]; do
      echo "${name}: service failed, restarting" >&2
      run sleep 1 || true
    done
  '';
in
lib.throwIf (process.usageSpec != null && flagVariables != [ ])
  "${name}: with `process.usageSpec`, `process.argv` must not refer to these variables of app parameters, because the arguments of a user replace `process.argv`: ${lib.concatStringsSep ", " flagVariables}."
  pkgs.writeShellApplication
  {
    inherit name;
    runtimeInputs = [ pkgs.coreutils ];
    passthru.help = helpText;
    text = ''
      XDG_CONFIG_HOME=''${XDG_CONFIG_HOME:-$(mktemp --directory)}
      export XDG_CONFIG_HOME
      ${lib.concatMapStrings linkConfigFile enabledConfigFiles}
      ${if supervise then runSupervisor else "exec ${startScript} \"$@\""}
    '';
  }
