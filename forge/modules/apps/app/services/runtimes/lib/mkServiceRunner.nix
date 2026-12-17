# Build the executable that starts a service component.
#
# The executable puts `process.configData` into `$XDG_CONFIG_HOME` (a new
# temporary directory if the variable is not set), runs
# `process.preStart` and then runs `process.command`.
#
# The service gets `process.argv` as double-quoted shell words. Thus, `$VAR` and
# `${VAR}` expand at service start and each item stays one argument. `$$` is a
# literal `$`. Other shell syntax has no special meaning.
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
  # Environment variables of the app parameters at runtime, with their defaults
  # (see `apps.<name>.runtimeParameters`). Each variable which is not set is set
  # to its default. References to the variables are expanded in
  # `process.environment` and replaced in the `configData` files with
  # `runtimeParameters`.
  parameters ? { },
}:
# Only the supervisor runs `generateSecrets`, it would be silently ignored otherwise.
assert lib.assertMsg (
  generateSecrets != "" -> supervise
) "mkServiceRunner ${name}: `generateSecrets` requires `supervise = true`.";
let
  inherit (service) process;
  inherit (process) command;

  esc = lib.escapeShellArg;

  enabledConfigFiles = lib.filter (file: file.enable) (lib.attrValues process.configData);

  # `"${file.finalSource}"` copies a path value to the store. `toString` does not.
  linkConfigFile = file: ''
    echo ${esc "Config: ${file.path} -> ${file.finalSource}"} >&2
    mkdir --parents "$XDG_CONFIG_HOME"/${esc (dirOf file.path)}
    ln --symbolic --force ${esc "${file.finalSource}"} "$XDG_CONFIG_HOME"/${esc file.path}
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

  # Set the parameters which are not set in the environment to their defaults.
  exportParameters = lib.concatMapAttrsStringSep "\n" (env: default: ''
    if [ -z "''${${env}+set}" ]; then
      ${env}=${esc default}
    fi
    export ${env}
  '') parameters;

  # Environment variables with references to the parameters, expanded as
  # `process.argv`.
  exportParameterEnvironment = lib.concatMapAttrsStringSep "\n" (
    name: value: "export ${name}=${quoteArg value}"
  ) (lib.filterAttrs (_: lib.hasInfix "\${FORGE_PARAMETER_") process.environment);

  configFilesToCopy = lib.filter (
    file: file.secrets != [ ] || file.runtimeParameters != [ ]
  ) enabledConfigFiles;

  # Replace the linked file with a copy readable only by the service.
  #
  # Replace each reference to a parameter (`${FORGE_PARAMETER_<NAME>}`) in it
  # with its value, literally.
  #
  # Replace each `__<secret-name>__` in it with the secret. `replace-secret`
  # reads each secret from its file, so the secret is not in a command line.
  copyConfigFile =
    file:
    let
      target = ''"$XDG_CONFIG_HOME"/${esc file.path}'';
    in
    ''
      install -m 600 ${esc "${file.finalSource}"} ${target} || exit 1
      ${lib.optionalString (file.runtimeParameters != [ ]) ''
        content=$(cat ${target}; printf x) || exit 1
        content=''${content%x}
        ${lib.concatMapStrings (env: ''
          content=''${content//${esc "\${${env}}"}/"''$${env}"}
        '') (lib.attrNames parameters)}
        printf '%s' "$content" > ${target} || exit 1
      ''}
      ${lib.concatMapStrings (secret: ''
        ${pkgs.replace-secret}/bin/replace-secret ${esc "__${secret}__"} "$CREDENTIALS_DIRECTORY"/${esc secret} ${target} || exit 1
      '') file.secrets}
    '';

  startScript = pkgs.writeShellScript "${name}-start" ''
    ${exportSecrets}
    ${exportParameterEnvironment}
    ${lib.concatMapStrings copyConfigFile configFilesToCopy}
    command=${esc (if lib.isDerivation command then lib.getExe command else command)}
    args=(${lib.concatMapStringsSep " " quoteArg process.argv})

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
    while [ -z "$stopping" ] && ! run ${startScript} && [ -z "$stopping" ]; do
      echo "${name}: service failed, restarting" >&2
      run sleep 1 || true
    done
  '';
in
pkgs.writeShellApplication {
  inherit name;
  runtimeInputs = [ pkgs.coreutils ];
  text = ''
    XDG_CONFIG_HOME=''${XDG_CONFIG_HOME:-$(mktemp --directory)}
    export XDG_CONFIG_HOME
    ${exportParameters}
    ${lib.concatMapStrings linkConfigFile enabledConfigFiles}
    ${if supervise then runSupervisor else "exec ${startScript}"}
  '';
}
