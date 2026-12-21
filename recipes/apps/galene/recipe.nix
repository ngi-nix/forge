{
  forge-lib,
  lib,
  config,
  pkgs,
  ...
}:
let
  app = config.apps.galene;
  inherit (app.services.components.galene) endpoints;
  inherit (app.services.components.galene.process) stateDir;
  inherit (app.parameters)
    port
    turnPort
    turnAddress
    ;

  # The default password of the `demo` operator (in containers, in the NixOS VM and in tests).
  operatorPassword = app.services.components.galene.secrets.operator-password.value;

  galene = pkgs.pkgsOriginal.galene;

  usageSnippets = forge-lib.snippets.usage app;

  # The web interface is served by the reverse proxy.
  webUrl = app.services.reverseProxy.localUrl;

  # Definition of the `demo` group. Galene reads one JSON file for each group.
  # The service puts the operator password into the placeholder when it starts.
  demoGroup = pkgs.writeText "demo.json" (
    builtins.toJSON {
      description = "Demo group";
      public = true;
      users.demo = {
        password = "__operator-password__";
        permissions = "op";
      };
    }
  );
in
{
  pkgs.galene = {
    build.builders.identity = {
      enable = true;
      derivation = galene;
    };
  };

  apps.galene = {
    displayName = "Galene";
    description = "Videoconference server that is easy to deploy and needs few server resources.";
    longDescription = ''
      Galene is a videoconference server for lectures, meetings and conferences.
      It supports video, audio, screen sharing, text chat and recording.
      Users join a group in the web browser, without a separate client program.
      Galene has a built-in TURN server, thus clients behind NAT can connect.
    '';
    usage = ''
      Open the group `demo` on [${webUrl}/group/demo/](${webUrl}/group/demo/).
      Log in with the user `demo` and the password `${operatorPassword}`. This user is an operator of the group.

      ${usageSnippets.self-signed-certificate}

      The web browsers send audio and video through the built-in TURN server on the address `${turnAddress}` and the port `${toString endpoints.turn.forwardedPort}` (UDP and TCP).

      This configuration is for evaluation only. Before you use Galene in production, set the `turnAddress` parameter to the public IPv4 address of the server.
    '';

    categories = with forge-lib.categories; [ VideoConference ];

    icon = ./icon.svg;

    parameters = {
      port = {
        value = 8443;
        description = "Internal port of the HTTPS web interface, served by the reverse proxy.";
      };
      turnPort = {
        value = 1194;
        description = "UDP and TCP port of the built-in TURN server. The host must forward the same port number to the server.";
      };
      turnAddress = {
        value = "127.0.0.1";
        description = "Public IPv4 address of the built-in TURN server. The web browsers send audio and video to this address.";
      };
    };

    links = {
      website = "https://galene.org";
      source = "https://github.com/jech/galene";
      docs = "https://galene.org/galene-install.html";
    };

    ngi.grants = {
      Core = [ "Galene" ];
      Commons = [ "Galene-UX" ];
    };

    services = {
      components.galene = {
        process = {
          command = galene;
          argv = [
            "-http"
            ":${toString port}"
            # Galene listens on all addresses and tells the clients to use this address.
            "-turn"
            "${turnAddress}:${toString turnPort}"
            # Galene creates a self-signed TLS certificate in this directory,
            # for the connection from the reverse proxy.
            "-data"
            "${stateDir}/data"
            "-groups"
            "$XDG_CONFIG_HOME/galene/groups"
            "-recordings"
            "${stateDir}/recordings"
            "-static"
            "${galene.static}/static"
          ];
          preStart = ''
            mkdir --parents ${stateDir}/data ${stateDir}/recordings
          '';
          packages = [ pkgs.coreutils ];
          configData."galene/groups/demo.json" = {
            source = demoGroup;
            path = "galene/groups/demo.json";
            secrets = [ "operator-password" ];
          };
        };
        secrets.operator-password = {
          value = "demo";
          # The password is put into a JSON string without escapes.
          description = "Password of the `demo` operator user in the `demo` group. Do not use `\"` or `\\` characters.";
        };
        endpoints = {
          https = {
            inherit port;
            appProtocol = "https";
            proxy.path = "/";
          };
          turn = {
            port = turnPort;
            protocol = "udp";
            appProtocol = "turn";
          };
          turn-tcp = {
            port = turnPort;
            appProtocol = "turn";
          };
        };
        healthcheck = {
          enable = true;
          test = [
            "${lib.getExe pkgs.curl}"
            "--fail"
            "--silent"
            "--insecure"
            "--output"
            "/dev/null"
            "https://localhost:${toString port}/"
          ];
          packages = [ pkgs.curl ];
          startPeriod = "30s";
        };
      };

      runtimes = {
        container.enable = true;
        nixos.enable = true;
      };
    };

    test.services.script = ''
      # Through the reverse proxy, with a self-signed certificate
      curl="curl --fail --silent --insecure --retry 10 --retry-max-time 120 --retry-all-errors"
      url="https://localhost"

      # The web interface and the demo group are available.
      $curl $url/ | grep "<title>Gal" >/dev/null
      $curl $url/public-groups.json | grep '"demo"' >/dev/null
      $curl $url/group/demo/.status | grep '"name":"demo"' >/dev/null
      # The addresses that Galene gives to the clients are the addresses of the proxy.
      $curl $url/group/demo/.status | grep '"location":"https://localhost/group/demo/"' >/dev/null
      # The proxy forwards WebSocket connections.
      # The connection stays open, thus `curl` always stops at the time limit.
      response=$(curl --http1.1 --silent --insecure --max-time 5 --include --header "Origin: $url" \
        --header "Connection: Upgrade" --header "Upgrade: websocket" \
        --header "Sec-WebSocket-Version: 13" --header "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" \
        $url/ws | tr -d '\0' || true)
      echo "$response" | grep "101 Switching Protocols" >/dev/null

      # The group definition of the running service contains the operator password.
      # Read it through `/proc`, which works for the NixOS service and for the container.
      for proc in /proc/[0-9]*; do
        if [ "$(cat $proc/comm 2>/dev/null)" = galene ]; then
          config_home=$(tr '\0' '\n' <$proc/environ | grep '^XDG_CONFIG_HOME=' | cut --delimiter = --fields 2-)
          group_file=$proc/root$config_home/galene/groups/demo.json
        fi
      done
      grep --fixed-strings ${lib.escapeShellArg ''"password":${builtins.toJSON operatorPassword}''} "$group_file" >/dev/null
      if grep --fixed-strings "__operator-password__" "$group_file"; then
        exit 1
      fi

      # The built-in TURN server listens on the TCP port.
      curl --silent --max-time 5 telnet://localhost:${toString turnPort} </dev/null || [ $? -eq 28 ]
    '';
  };
}
