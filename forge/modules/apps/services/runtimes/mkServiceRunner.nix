# Build the executable that starts a service component.
#
# The executable puts `process.configData` into `$XDG_CONFIG_HOME` (a new
# temporary directory if the variable is not set), runs
# `process.preStart` and then runs `process.command`.
#
# If `configOverrideDir` contains a file at the `path` of a `process.configData`
# item, the service gets that file instead of the file from the build.
#
# The service gets `process.argv` as double-quoted shell words. Thus, `$VAR` and
# `${VAR}` expand at service start and each item stays one argument. `$$` is a
# literal `$`. Other shell syntax has no special meaning.
#
# The service then gets the flags of `process.environment` and last the arguments
# of the executable. Thus, a user can give more arguments to a built service.
#
# Set `parseArguments` if a user controls the arguments of the executable, for
# example in a container. The executable then removes these arguments before it
# forwards the other arguments to the service:
#
# - A flag of `process.environment` sets the value of that variable. Thus, the
#   service gets the flag one time.
# - `--forge-set <path>:<field>=<value>` sets one field of a `process.configData`
#   item that has a `format`. The value is parsed as YAML.
# - `--forge-help` shows the available configuration and stops.
# - `--` stops the parsing. The service gets all arguments after it.
{
  lib,
  pkgs,
  name,
  service,
  setup ? "",
  # Set to `true` if no service manager controls the process, for example in a
  # container. The executable then runs `setup` one time, restarts the service
  # after a failure and forwards termination signals to the service. It also
  # collects orphaned processes when it runs as PID 1.
  supervise ? false,
  configOverrideDir ? null,
  parseArguments ? false,
}:
let
  inherit (service) process;
  inherit (process) command;

  esc = lib.escapeShellArg;

  enabledConfigFiles = lib.filter (file: file.enable) (lib.attrValues process.configData);

  # `"${file.source}"` copies a path value to the store. `toString` does not.
  linkConfigFile = file: ''
    source=${esc "${file.source}"}
    ${lib.optionalString (configOverrideDir != null) ''
      override=${esc "${configOverrideDir}/${file.path}"}
      if [ -e "$override" ]; then source=$override; fi
    ''}
    echo ${esc "Config: ${file.path} -> "}"$source" >&2
    mkdir --parents "$XDG_CONFIG_HOME"/${esc (dirOf file.path)}
    ln --symbolic --force "$source" "$XDG_CONFIG_HOME"/${esc file.path}
  '';

  setupScript = pkgs.writeShellScript "${name}-setup" setup;

  quoteArg =
    arg:
    ''"${lib.replaceStrings [ "\\" "\"" "`" "$(" "$$" ] [ "\\\\" "\\\"" "\\`" "\\$(" "\\$" ] arg}"'';

  addFlag =
    name: variable:
    let
      value = "\"\${${name}:-}\"";
      flag = esc variable.flag;
    in
    if variable.type == "boolean" then
      ''
        if [ ${value} = true ]; then args+=(${flag}); fi
      ''
    else
      ''
        if [ -n ${value} ]; then args+=(${flag} ${value}); fi
      '';

  flagVariables = lib.filterAttrs (_: variable: variable.flag != null) process.environment;

  fieldFiles = lib.filter (file: file.format != null) enabledConfigFiles;

  parseFlag =
    name: variable:
    let
      flag = esc variable.flag;
      flagWithValue = ''
        ${flag}=*)
          export ${name}="''${1#*=}"
          shift
          ;;
      '';
    in
    if variable.type == "boolean" then
      ''
        ${flag})
          export ${name}=true
          shift
          ;;
        ${flagWithValue}
      ''
    else
      ''
        ${flag})
          needValue "$@"
          export ${name}="$2"
          shift 2
          ;;
        ${flagWithValue}
      '';

  help = pkgs.writeText "${name}-help" (
    let
      section = title: lines: lib.optionalString (lines != [ ]) "\n${title}\n${lib.concatStrings lines}";

      describeVariable =
        name: variable:
        let
          details = lib.filter (detail: detail != null) [
            variable.description
            (if variable.enum != null then "One of: ${lib.concatStringsSep ", " variable.enum}." else null)
            (
              if variable.default == null then
                null
              else if variable.default == "" then
                "Default: empty."
              else if lib.isBool variable.default then
                "Default: ${lib.boolToString variable.default}."
              else
                "Default: ${toString variable.default}."
            )
          ];
        in
        "  ${name}${
            lib.optionalString (variable.flag != null) ", ${variable.flag}"
          }\n      ${lib.concatStringsSep " " details}\n";

      describeFile =
        file: "  ${file.path}${lib.optionalString (file.format != null) " (${file.format})"}\n";

      # A link to an upstream reference, as the last line of a section.
      describeReference = title: link: lib.optional (link != null) "  ${title}: ${link}\n";
    in
    lib.concatStrings [
      "Arguments are given to the service, except for the arguments in this list.\n"
      (section "Environment variables (name, flag):" (
        let
          variables =
            lib.mapAttrsToList describeVariable process.publicEnvironment
            ++ describeReference "Other variables of the service" process.references.environment;
        in
        lib.optionals (variables != [ ]) [
          "  Set a variable with -e NAME=value before the image name, or give its flag\n  after the image name.\n\n"
        ]
        ++ variables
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
      (section "Options:" (
        lib.optional (fieldFiles != [ ])
          "  --forge-set <path>:<field>=<value>\n      Set one field of a configuration file with a format. Example: --forge-set ${(lib.head fieldFiles).path}:server.port=8080\n"
        ++ [
          "  --forge-help\n      Show this text.\n"
          "  --\n      Give all next arguments to the service.\n"
        ]
        ++ describeReference "Other arguments of the service" process.references.commandLine
      ))
    ]
  );

  parseArgumentsScript = ''
    needValue() {
      if [ "$#" -lt 2 ]; then
        echo ${esc "${name}: "}"$1 needs a value" >&2
        exit 64
      fi
    }

    fields=()
    forwarded=()
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --)
          shift
          forwarded+=("$@")
          break
          ;;
        --forge-help)
          cat ${help}
          exit 0
          ;;
        --forge-set)
          needValue "$@"
          fields+=("$2")
          shift 2
          ;;
        --forge-set=*)
          fields+=("''${1#*=}")
          shift
          ;;
        ${lib.concatStrings (lib.mapAttrsToList parseFlag flagVariables)}
        *)
          forwarded+=("$1")
          shift
          ;;
      esac
    done
    set -- "''${forwarded[@]}"
  '';

  # The file in `$XDG_CONFIG_HOME` can be a link to a read-only file. Thus, this
  # replaces the file and does not change it in place.
  setFields =
    if fieldFiles == [ ] then
      ''
        if [ "''${#fields[@]}" -gt 0 ]; then
          echo ${esc "${name}: this service has no file for --forge-set"} >&2
          exit 64
        fi
      ''
    else
      ''
        setField() {
          local spec=$1 path assignment format
          path=''${spec%%:*}
          assignment=''${spec#*:}
          if [ "$path" = "$spec" ] || [ "''${assignment#*=}" = "$assignment" ]; then
            echo ${esc "${name}: "}"--forge-set needs <path>:<field>=<value>, not: $spec" >&2
            exit 64
          fi
          case "$path" in
            ${lib.concatMapStrings (file: ''
              ${esc file.path})
                format=${file.format}
                ;;
            '') fieldFiles}
            *)
              echo ${esc "${name}: "}"--forge-set cannot change: $path" >&2
              echo ${esc "Files that it can change: ${lib.concatMapStringsSep " " (file: file.path) fieldFiles}"} >&2
              exit 64
              ;;
          esac

          local target=$XDG_CONFIG_HOME/$path patched
          patched=$(mktemp "$target.XXXXXX")
          value=''${assignment#*=} ${lib.getExe pkgs.yq-go} --input-format "$format" --output-format "$format" \
            ".''${assignment%%=*} = (strenv(value) | from_yaml)" "$target" >"$patched"
          chmod --reference="$target" "$patched"
          mv --force "$patched" "$target"
          echo "Config: $path: set ''${assignment%%=*} in $target" >&2
        }

        for spec in "''${fields[@]}"; do
          setField "$spec"
        done
      '';

  startScript = pkgs.writeShellScript "${name}-start" ''
    command=${esc (if lib.isDerivation command then lib.getExe command else command)}
    args=(${lib.concatMapStringsSep " " quoteArg process.argv})
    ${lib.concatStrings (lib.mapAttrsToList addFlag flagVariables)}
    args+=("$@")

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
pkgs.writeShellApplication {
  inherit name;
  runtimeInputs = [ pkgs.coreutils ];
  text = ''
    ${lib.optionalString parseArguments parseArgumentsScript}
    XDG_CONFIG_HOME=''${XDG_CONFIG_HOME:-$(mktemp --directory)}
    export XDG_CONFIG_HOME
    ${lib.concatMapStrings linkConfigFile enabledConfigFiles}
    ${lib.optionalString parseArguments setFields}
    ${if supervise then runSupervisor else "exec ${startScript} \"$@\""}
  '';
}
