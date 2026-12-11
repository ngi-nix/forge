{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.tau-radio;

  # Placeholder of the password in the configuration file when the password is
  # read from `passwordFile` at the first run.
  passwordPlaceholder = "__password-file__";

  # `tau-radio` reads `$XDG_CONFIG_HOME/tau/config.toml` and asks for the values
  # interactively when the file does not exist.
  # On its first run, the launcher writes this configuration
  # with the parameters of the app.
  configFile = pkgs.replaceVars ./config.toml {
    inherit (app.parameters)
      username
      url
      audioInterface
      recordFile
      ;
    password =
      if app.parameters.passwordFile == "" then app.parameters.password else passwordPlaceholder;
    upstreamPort = toString app.parameters.upstreamPort;
    tls = lib.boolToString app.parameters.tls;
  };

  tau-radio = pkgs.writeShellApplication {
    name = "tau-radio";
    runtimeInputs = [ pkgs.coreutils ];
    text = lib.concatStringsSep "\n" (
      [
        # `--help` must not write a configuration file.
        ''
          if [ "''${1:-}" = "--help" ] || [ "''${1:-}" = "-h" ]; then
            exec ${lib.getExe pkgs.tau-radio} "$@"
          fi
        ''
        # The program reads its configuration from this file, and asks for the
        # values interactively when the file does not exist.
        ''
          config="''${XDG_CONFIG_HOME:-''${HOME:?HOME must be set}/.config}/tau/config.toml"
        ''
        # Keep a configuration which the user already has, for example one which
        # they edited or created with `tau-radio --reset-config`.
        ''
          if [ -e "$config" ]; then
            exec ${lib.getExe pkgs.tau-radio} "$@"
          fi
        ''
        # Write the configuration of this app, with the parameters of the recipe.
        ''
          mkdir --parents "$(dirname "$config")"
          install --mode 600 ${configFile} "$config"
        ''
      ]
      ++ lib.optionals (app.parameters.passwordFile != "") [
        # Read the password from the file of the deployment. The configuration is
        # removed when the file cannot be read, so that the next run starts over
        # instead of keeping the placeholder.
        ''
          passwordFile=${lib.escapeShellArg app.parameters.passwordFile}
          if [ ! -r "$passwordFile" ]; then
            echo "tau-radio: cannot read the password file $passwordFile" >&2
            rm --force "$config"
            exit 1
          fi
          ${pkgs.replace-secret}/bin/replace-secret ${lib.escapeShellArg passwordPlaceholder} "$passwordFile" "$config"
        ''
      ]
      ++ [
        # Report the new configuration and start the program.
        ''
          echo "tau-radio: wrote configuration to $config" >&2

          exec ${lib.getExe pkgs.tau-radio} "$@"
        ''
      ]
    );
  };
in
{
  apps.tau-radio = {
    displayName = "Tau Radio";
    description = "Webradio client that captures an audio device and streams it to tau-tower.";
    categories = with forge-lib.categories; [ Network ];
    usage = ''
      Tau Radio is the client half of Tau: it captures an audio device, encodes it
      to Ogg Opus, records it locally, and streams it to a
      [tau-tower](app/tau-tower) server, which serves it to the listeners.

      #### Usage

      ```bash
      # Start with an audio device and a server from the app parameters
      nix run .#apps.tau-radio.program

      # Or from a shell environment with the program in `PATH`
      nix shell .#apps.tau-radio

      tau-radio --url 127.0.0.1 --upstream-port ${toString app.parameters.upstreamPort}
      ```

      On its first run, the launcher writes the configuration of this app to
      `$XDG_CONFIG_HOME/tau/config.toml`, which the program otherwise asks for
      interactively:

      - Server `${app.parameters.url}:${toString app.parameters.upstreamPort}`, user `${app.parameters.username}` (`tls = ${lib.boolToString app.parameters.tls}`)
      - Audio device `audio_interface = "${app.parameters.audioInterface}"`
      - Local recording in `$HOME/tau/recordings/${app.parameters.recordFile}`, disable it with `--no-recording`

      The configuration is kept once it exists, so remove the file or run
      `tau-radio --reset-config` to get the values again. For a different server
      or password, edit the file instead of using `nix run` again.

      A deployment reads the password from a file rather than from the Nix store:

      ```nix
      forge.apps.tau-radio.parameters.passwordFile.value = lib.mkForce "/run/agenix/tau-radio-password";
      ```

      #### Audio device

      `audio_interface` must match the name of an input device character for
      character, and it must run at 48 kHz. `pipewire` captures the monitor of the
      default output device, which is how system audio is streamed. List the real
      names of the inputs with `pactl list sources short`.

      A NixOS deployment installs the launcher on the machine:

      ```nix
      # In the `modules` of a NixOS system
      ngi-forge.packages.<system>.apps.tau-radio.nixosModules.default
      ```
    '';

    links = {
      source = "https://github.com/tau-org/tau-radio";
      docs = "https://github.com/tau-org/tau-radio#choose-your-audio-device";
    };

    ngi.grants = {
      Core = [
        "Tau"
      ];
    };

    parameters = {
      username = {
        value = "user";
        description = "Username which the tau-tower source stream accepts.";
      };
      password = {
        value = "password";
        description = ''
          Password which the tau-tower source stream accepts. It is stored in the
          Nix store as a build-time value and only links the client to the server,
          it does not protect the stream. Set `passwordFile` instead to keep it
          out of the store.
        '';
      };
      passwordFile = {
        value = "";
        description = ''
          Absolute path of a file with the password, which is read when the
          configuration is written on the first run. Takes precedence over the
          `password` parameter.
        '';
      };
      url = {
        value = "127.0.0.1";
        description = "Address of the tau-tower server, without a scheme and without the stream path.";
      };
      upstreamPort = {
        value = 3001;
        description = "Port of the tau-tower server to which the stream is sent (`sourcePort` of tau-tower).";
      };
      audioInterface = {
        value = "pipewire";
        description = "Name of the audio input device to capture, matched character for character.";
      };
      recordFile = {
        value = "tau.ogg";
        description = "Name of the local recording of the stream in `$HOME/tau/recordings`.";
      };
      tls = {
        value = false;
        description = "Connect to tau-tower over TLS, which needs a reverse proxy in front of the server.";
      };
    };

    programs = {
      mainPackage = tau-radio;
      packages = [ tau-radio ];
      runtimes = {
        program.enable = true;
        shell.enable = true;
      };
    };

    services.runtimes.nixos = {
      enable = true;
      packages = [ tau-radio ];
    };

    test.programs = {
      script = lib.concatStringsSep "\n" [
        # The launcher needs `HOME` (or `XDG_CONFIG_HOME`) to write the
        # configuration of the app on the first run.
        ''
          export HOME=$PWD/home
          mkdir --parents "$HOME"

          tau-radio --version
        ''
        # The configuration is written with the parameters of the app.
        ''
          config="$HOME/.config/tau/config.toml"
          test -s "$config"
          grep --quiet '^username = "${app.parameters.username}"$' "$config"
          grep --quiet '^url = "${app.parameters.url}"$' "$config"
          grep --quiet '^upstream_port = ${toString app.parameters.upstreamPort}$' "$config"
          grep --quiet '^tls = ${lib.boolToString app.parameters.tls}$' "$config"
        ''
        # An existing configuration is used instead of asking for one:
        # with an unknown audio device, the program fails with that device,
        # and it does not print the prompt of the missing configuration file.
        ''
          sed --in-place 's/^audio_interface = .*/audio_interface = "no-such-device"/' "$config"

          if tau-radio >stdout 2>stderr; then
            echo "tau-radio unexpectedly started with an unknown audio device" >&2
            exit 1
          fi

          grep --quiet --extended-regexp 'does not match anything on your system|Could not list input devices' stderr

          if grep --quiet 'No config found' stderr; then
            echo "tau-radio did not read the configuration file" >&2
            exit 1
          fi
        ''
      ];
    };

    test.services = {
      packages = [ pkgs.coreutils ];
      script = lib.concatStringsSep "\n" [
        # A NixOS deployment installs the launcher in the system profile.
        ''
          tau-radio --help >help.txt
          grep --quiet 'Webradio client' help.txt
        ''
        # The launcher writes the configuration of the app, so that the program
        # does not ask for it interactively.
        ''
          export HOME=/tmp/tau-radio-home
          unset XDG_CONFIG_HOME
          mkdir --parents "$HOME"

          tau-radio --version

          config="$HOME/.config/tau/config.toml"
          test -s "$config"
          grep --quiet '^audio_interface = "${app.parameters.audioInterface}"$' "$config"
        ''
      ];
    };
  };
}
