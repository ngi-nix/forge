{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.tau-tower;

  broadcastPort = app.parameters.broadcastPort;
  sourcePort = app.parameters.sourcePort;

  # The default value of the secret, which the container runtime,
  # the NixOS VM and the tests use. NixOS deployments generate their own password instead.
  sourcePassword = app.services.components.tau-tower.secrets.source-password.value;
in
{
  apps.tau-tower = {
    displayName = "Tau Tower";
    description = "Webradio server that rebroadcasts the stream of a tau-radio source to listeners.";
    categories = with forge-lib.categories; [ Network ];
    usage = ''
      Tau Tower is the server half of Tau: it receives one audio stream
      from a [tau-radio](app/tau-radio) source and serves it to any number of listeners
      as an Ogg Opus web radio. Modelled after Icecast, the stream can be used
      in an `audio` element of any website, for example as the background
      of an Asciinema recording.

      #### Listeners

      The stream is available at
      [http://localhost:${toString app.services.components.tau-tower.endpoints.broadcast.forwardedPort}/tau.ogg](http://localhost:${toString app.services.components.tau-tower.endpoints.broadcast.forwardedPort}/tau.ogg),
      and the broadcast port serves a page linking to it. The stream stays empty
      until a source connects.

      #### Source

      Start the client of this pair and point it at the server:

      ```bash
      nix run .#apps.tau-radio.program
      ```

      The source of this instance authenticates with the username
      `${app.parameters.username}` and the password `${sourcePassword}`.

      A NixOS deployment generates the password on the first boot instead. Set
      `forge.apps.tau-tower.secrets.tau-tower.source-password` to the file that
      holds it, and give the same password to the client.

      The credentials only link a client to this server, they do not protect the
      stream: everyone who can reach the broadcast port can listen to it.
    '';

    links = {
      source = "https://github.com/tau-org/tau-tower";
      docs = "https://github.com/tau-org/tau-tower/blob/main/docs/self-hosting.md";
    };

    ngi.grants = {
      Core = [
        "Tau"
      ];
    };

    parameters = {
      username = {
        value = "user";
        description = "Username which the tau-radio source authenticates with.";
      };
      sourcePort = {
        value = 3001;
        description = "Port to which tau-radio sends the audio stream.";
      };
      broadcastPort = {
        value = 3002;
        description = "Port from which the listeners receive the audio stream.";
      };
      broadcastEndpoint = {
        value = "tau.ogg";
        description = "Path of the stream on the broadcast port.";
      };
    };

    services = {
      components.tau-tower = {
        process.command = pkgs.tau-tower;
        process.configData."tau/tower.toml" = {
          source = ./tower.toml;
          path = "tau/tower.toml";
          parameters = [
            "username"
            "sourcePort"
            "broadcastPort"
            "broadcastEndpoint"
          ];
          secrets = [ "source-password" ];
        };
        secrets.source-password = {
          value = "password";
          description = "Password of the tau-radio source stream (user `${app.parameters.username}`).";
          # The password is written into `tower.toml` when the service starts, as
          # the interactive setup of the program does. A NixOS deployment
          # generates its own password, which the client must use too.
          generator = "${pkgs.openssl}/bin/openssl rand -hex 16";
        };
        endpoints = {
          source = {
            port = sourcePort;
            appProtocol = "websocket";
          };
          broadcast = {
            port = broadcastPort;
          };
        };
      };

      runtimes = {
        container.enable = true;
        nixos.enable = true;
      };
    };

    test.services = {
      packages = [ pkgs.curl ];
      script = lib.concatStringsSep "\n" [
        # The broadcast port serves a page which links to the stream.
        ''
          curl="curl --retry 5 --retry-max-time 120 --retry-all-errors"
          $curl --fail "http://localhost:${toString broadcastPort}/" | grep "Audio Stream"
        ''
        # The source port upgrades to a websocket only with the credentials of
        # `tower.toml`, which proves that parameters and the secret were
        # substituted into the configuration file.
        ''
          handshake() {
            curl --silent --output /dev/null --write-out '%{http_code}' --max-time 5 \
              --http1.1 \
              --header 'Connection: Upgrade' \
              --header 'Upgrade: websocket' \
              --header 'Sec-WebSocket-Version: 13' \
              --header 'Sec-WebSocket-Key: x3JJHMbDL1EzLkh9GBhXDw==' \
              "$@" || true
          }
        ''
        # No credentials are rejected.
        ''
          test "$(handshake "http://localhost:${toString sourcePort}/")" = 401
        ''
        # The configured credentials are accepted.
        ''
          test "$(handshake \
            --header 'username: ${app.parameters.username}' \
            --header 'password: ${sourcePassword}' \
            "http://localhost:${toString sourcePort}/")" = 101
        ''
      ];
    };
  };
}
