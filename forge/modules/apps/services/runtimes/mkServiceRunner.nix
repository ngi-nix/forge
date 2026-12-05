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
# - The flag of an option of `process.commandOptions` sets that option. The
#   service gets the arguments of the option with that value in place of the
#   arguments of the default value.
# - The flag of a declared field of a `process.publicConfig` file sets that
#   field.
# - `--forge-set <path>:<field>=<value>` sets one field of a `process.configData`
#   item that has a `format`, also a field that has no flag. The value is parsed
#   as YAML.
# - `--forge-help` shows the available configuration and stops.
# - `--` stops the parsing. The service gets all arguments after it.
#
# A boolean flag without a value sets `true`. Other flags take the value as the
# next argument or after `=`. The build fails if two of these flags are equal.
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

  # The options of `process.commandOptions`, with the name of the environment
  # variable that contains the value from the flag of the option. The runner
  # removes these variables before it starts the service.
  commandOptions = lib.optionals parseArguments (
    lib.imap0 (
      index: name:
      process.commandOptions.${name}
      // {
        inherit name;
        variable = "FORGE_OPTION_${toString index}";
      }
    ) (lib.attrNames process.commandOptions)
  );

  optionVariables = lib.concatMapStringsSep " " (option: option.variable) commandOptions;

  # Shell code that adds the arguments of `process.argv` to `args`. Each
  # option of `commandOptions` replaces its arguments if its flag set it. Options that add arguments at the same position (`length = 0`) come
  # before an option that replaces the argument at that position.
  argvScript =
    let
      words = list: words' (map quoteArg list);
      value = option: "\"\$${option.variable}\"";
      optionArgs =
        option:
        if option.values != null then
          ''
            case ${value option} in
              ${lib.concatStrings (
                lib.mapAttrsToList (choice: list: ''
                  ${esc choice})
                    ${if list == [ ] then ":" else words list}
                    ;;
                '') option.values
              )}
            esac
          ''
        else
          words' (map (parts: lib.concatMapStringsSep (value option) quoteArg parts) option.template);
      words' = list: lib.optionalString (list != [ ]) "args+=(${lib.concatStringsSep " " list})\n";
      optionScript = option: ''
        if [ -n "''${${option.variable}+set}" ]; then
          ${optionArgs option}
        else
          ${if option.baseline == [ ] then ":" else words option.baseline}
        fi
      '';
      sorted = lib.sort (
        a: b: a.start < b.start || (a.start == b.start && a.length == 0 && b.length != 0)
      ) commandOptions;
      go =
        position: options:
        if options == [ ] then
          words (lib.drop position process.argv)
        else
          let
            option = lib.head options;
          in
          words (lib.sublist position (option.start - position) process.argv)
          + optionScript option
          + go (option.start + option.length) (lib.tail options);
    in
    "args=()\n" + go 0 sorted;

  # A function that checks the value of an option and puts it in the variable
  # of the option.
  setOption = option: ''
    ${option.variable}() {
      local value=$1
      ${
        if option.type == "boolean" then
          ''
            case "$value" in
              true | false) ;;
              *) optionError ${esc option.flag} "$value" "true or false" ;;
            esac
          ''
        else if option.enum != null then
          ''
            case "$value" in
              ${lib.concatMapStringsSep " | " esc option.enum}) ;;
              *) optionError ${esc option.flag} "$value" ${esc "one of: ${lib.concatStringsSep ", " option.enum}"} ;;
            esac
          ''
        else if option.type == "integer" then
          ''
            if ! [[ "$value" =~ ^-?[0-9]+$ ]]; then optionError ${esc option.flag} "$value" "an integer"; fi
            ${lib.optionalString (option.minimum != null) ''
              if [ "$value" -lt ${toString option.minimum} ]; then optionError ${esc option.flag} "$value" "at least ${toString option.minimum}"; fi
            ''}
            ${lib.optionalString (option.maximum != null) ''
              if [ "$value" -gt ${toString option.maximum} ]; then optionError ${esc option.flag} "$value" "at most ${toString option.maximum}"; fi
            ''}
          ''
        else
          ""
      }
      export ${option.variable}="$value"
    }
  '';

  setOptionScript = lib.optionalString (commandOptions != [ ]) ''
    unset ${optionVariables}

    optionError() {
      echo ${esc "${name}: "}"$1 needs $3, not: $2" >&2
      exit 64
    }

    ${lib.concatMapStrings setOption commandOptions}
  '';

  # A `case` item for each form of a flag. `action` gets the shell word of the
  # value.
  parseValueFlag =
    flag: boolean: action:
    let
      withValue = ''
        ${esc flag}=*)
          ${action "\"\${1#*=}\""}
          shift
          ;;
      '';
    in
    if boolean then
      ''
        ${esc flag})
          ${action "true"}
          shift
          ;;
        ${withValue}
      ''
    else
      ''
        ${esc flag})
          needValue "$@"
          ${action "\"$2\""}
          shift 2
          ;;
        ${withValue}
      '';

  parseOption =
    option:
    parseValueFlag option.flag (option.type == "boolean") (value: "${option.variable} ${value}");

  fieldFiles = lib.filter (file: file.format != null) enabledConfigFiles;

  # The flags of the declared fields of the files in `fieldFiles`.
  fieldFlags = lib.concatMap (
    file:
    lib.mapAttrsToList (flag: spec: spec // { inherit flag file; }) (
      process.publicConfig.${file.path}.flags or { }
    )
  ) fieldFiles;

  # A `yq` path expression, for example `.s3_api.s3_region`. A name with other
  # characters than letters, digits and `_` is quoted, for example `.["a-b"]`.
  fieldExpression =
    field:
    lib.concatMapStrings (
      name:
      if builtins.match "[A-Za-z_][A-Za-z0-9_]*" name != null then
        ".${name}"
      else
        ".[${builtins.toJSON name}]"
    ) field;

  parseField =
    spec:
    parseValueFlag spec.flag (spec.kind == "boolean") (
      value:
      "addField ${esc spec.file.path} ${esc (fieldExpression spec.field)} ${
        if spec.kind == "string" then "string" else "yaml"
      } ${value}"
    );

  reservedFlags = [
    "--"
    "--forge-help"
    "--forge-set"
  ];

  allFlags =
    reservedFlags
    ++ lib.mapAttrsToList (_: variable: variable.flag) flagVariables
    ++ map (option: option.flag) commandOptions
    ++ map (spec: spec.flag) fieldFlags;

  duplicateFlags = lib.unique (
    lib.filter (flag: lib.count (other: other == flag) allFlags > 1) allFlags
  );

  parseFlag =
    name: variable:
    parseValueFlag variable.flag (variable.type == "boolean") (value: "export ${name}=${value}");

  # The text of `--forge-help`. The image labels also contain it.
  helpText = (
    let
      section = title: lines: lib.optionalString (lines != [ ]) "\n${title}\n${lib.concatStrings lines}";

      describeVariable =
        name: variable:
        let
          details = lib.filter (detail: detail != null) [
            (
              if variable.description == null then
                null
              else
                lib.concatStringsSep " " (
                  lib.filter (line: line != "") (map lib.trim (lib.splitString "\n" variable.description))
                )
            )
            (if variable.enum != null then "One of: ${lib.concatStringsSep ", " variable.enum}." else null)
            (
              let
                minimum = variable.minimum or null;
                maximum = variable.maximum or null;
              in
              if minimum != null && maximum != null then
                "From ${toString minimum} to ${toString maximum}."
              else if minimum != null then
                "At least ${toString minimum}."
              else if maximum != null then
                "At most ${toString maximum}."
              else
                null
            )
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
      (section "Command line options:" (
        map (
          option:
          describeVariable "${option.flag}${lib.optionalString (option.type != "boolean") " <value>"}" (
            option // { flag = null; }
          )
        ) commandOptions
      ))
      (section "Fields of configuration files:" (
        map (
          spec:
          let
            public = process.publicConfig.${spec.file.path};
            schema = lib.foldl (schema: name: schema.properties.${name}) public.schema spec.field;
            default = lib.attrByPath spec.field null public.value;
          in
          describeVariable "${spec.flag}${lib.optionalString (spec.kind != "boolean") " <value>"}" {
            flag = null;
            description = lib.concatStringsSep " " (
              [ "Set ${lib.concatStringsSep "." spec.field} in ${spec.file.path}." ]
              ++ lib.optional (schema ? description) schema.description
              ++ lib.optional (spec.kind == "yaml") "The value is parsed as YAML."
            );
            enum = schema.enum or null;
            # The limits of a 64-bit integer give no information.
            minimum =
              if schema.minimum or null == -9223372036854775807 - 1 then null else schema.minimum or null;
            maximum = if schema.maximum or null == 9223372036854775807 then null else schema.maximum or null;
            default =
              if lib.isString default || lib.isBool default || lib.isInt default || lib.isFloat default then
                default
              else
                null;
          }
        ) fieldFlags
      ))
      (section "Options:" (
        lib.optional (fieldFiles != [ ])
          "  --forge-set <path>:<field>=<value>\n      Set one field of a configuration file with a format, also a field without a\n      flag. The value is parsed as YAML. Example: --forge-set ${(lib.head fieldFiles).path}:server.port=8080\n"
        ++ [
          "  --forge-help\n      Show this text.\n"
          "  --\n      Give all next arguments to the service.\n"
        ]
        ++ describeReference "Other arguments of the service" process.references.commandLine
      ))
    ]
  );

  help = pkgs.writeText "${name}-help" helpText;

  parseArgumentsScript = ''
    needValue() {
      if [ "$#" -lt 2 ]; then
        echo ${esc "${name}: "}"$1 needs a value" >&2
        exit 64
      fi
    }

    ${setOptionScript}
    fieldPaths=()
    fieldExpressions=()
    fieldModes=()
    fieldValues=()
    addField() {
      fieldPaths+=("$1")
      fieldExpressions+=("$2")
      fieldModes+=("$3")
      fieldValues+=("$4")
    }

    # Parse `<path>:<field>=<value>`.
    addFieldSpec() {
      local spec=$1 path assignment
      path=''${spec%%:*}
      assignment=''${spec#*:}
      if [ "$path" = "$spec" ] || [ "''${assignment#*=}" = "$assignment" ]; then
        echo ${esc "${name}: "}"--forge-set needs <path>:<field>=<value>, not: $spec" >&2
        exit 64
      fi
      addField "$path" ".''${assignment%%=*}" yaml "''${assignment#*=}"
    }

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
        ${parseValueFlag "--forge-set" false (value: "addFieldSpec ${value}")}
        ${lib.concatMapStrings parseOption commandOptions}
        ${lib.concatMapStrings parseField fieldFlags}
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
  # replaces the file and does not change it in place. A field in `string` mode
  # gets the value as it is. A field in `yaml` mode gets the value parsed as
  # YAML.
  setFields =
    if fieldFiles == [ ] then
      ''
        if [ "''${#fieldPaths[@]}" -gt 0 ]; then
          echo ${esc "${name}: this service has no file for --forge-set"} >&2
          exit 64
        fi
      ''
    else
      ''
        setField() {
          local path=$1 expression=$2 mode=$3 format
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

          local operand="strenv(value)"
          if [ "$mode" = yaml ]; then operand="(strenv(value) | from_yaml)"; fi

          local target=$XDG_CONFIG_HOME/$path patched
          patched=$(mktemp "$target.XXXXXX")
          value=$4 ${lib.getExe pkgs.yq-go} --input-format "$format" --output-format "$format" \
            "$expression = $operand" "$target" >"$patched"
          chmod --reference="$target" "$patched"
          mv --force "$patched" "$target"
          echo "Config: $path: set ''${expression#.} in $target" >&2
        }

        for index in "''${!fieldPaths[@]}"; do
          setField "''${fieldPaths[index]}" "''${fieldExpressions[index]}" "''${fieldModes[index]}" "''${fieldValues[index]}"
        done
      '';

  startScript = pkgs.writeShellScript "${name}-start" ''
    command=${esc (if lib.isDerivation command then lib.getExe command else command)}
    ${argvScript}
    ${lib.optionalString (commandOptions != [ ]) "unset ${optionVariables}"}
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
lib.throwIf (parseArguments && duplicateFlags != [ ])
  "${name}: these flags have more than one use: ${lib.concatStringsSep ", " duplicateFlags}. Rename an environment variable flag, a command line option or a field of a configuration file."
  pkgs.writeShellApplication
  {
    inherit name;
    runtimeInputs = [ pkgs.coreutils ];
    passthru.help = helpText;
    text = ''
      ${lib.optionalString parseArguments parseArgumentsScript}
      XDG_CONFIG_HOME=''${XDG_CONFIG_HOME:-$(mktemp --directory)}
      export XDG_CONFIG_HOME
      ${lib.concatMapStrings linkConfigFile enabledConfigFiles}
      ${lib.optionalString parseArguments setFields}
      ${if supervise then runSupervisor else "exec ${startScript} \"$@\""}
    '';
  }
