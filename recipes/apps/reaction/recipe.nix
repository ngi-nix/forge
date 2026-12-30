{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.reaction;
  usageSnippets = forge-lib.snippets.usage app;
in
{
  pkgs.reaction = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.reaction;
    };
  };

  apps.reaction = {
    displayName = "Reaction";
    description = "Scan logs and trigger automated actions based on pattern matches.";
    longDescription = ''
      reaction is a daemon that monitors program outputs and log streams in real time,
      matches patterns across configurable time windows, and runs custom commands or
      plugins when thresholds are reached (such as sending alerts, calling webhooks,
      restarting stalled workers, or updating access rules).
    '';
    categories = with forge-lib.categories; [
      Monitor
      Security
      System
    ];
    icon = ./icon.svg;
    usage = ''
      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      You can also enter a shell with the CLI via ${usageSnippets.run-shell}.

      ##### Validate and test pattern matching locally

      ```yaml file ${app.data."reaction.yml".name}
      ${app.data."reaction.yml"}
      ```

      Validate a YAML, JSON, or Jsonnet configuration:

      ```bash
      reaction test-config -c ${app.data."reaction.yml".name}
      ```

      Test a filter against a sample log line without starting the daemon:

      ```bash
      reaction test-filter -c ${app.data."reaction.yml".name} app.auth_alert "Failed login for alice from 192.0.2.10"
      ```

      ##### Trigger actions and inspect active daemon state

      Simulate an event on the running daemon (for example to test an alert or
      webhook action):

      ```bash
      reaction trigger app.auth_alert ip=192.0.2.10
      ```

      Inspect active matches and pending scheduled actions (such as follow-up
      recovery/cleanup actions):

      ```bash
      reaction show
      ```

      Clear active matches and run pending follow-up actions early:

      ```bash
      reaction flush
      ```

      ${usageSnippets.see-docs}
    '';

    links = {
      website = "https://reaction.ppom.me";
      docs = "https://reaction.ppom.me";
      source = "https://framagit.org/ppom/reaction";
    };

    ngi.grants = {
      Core = [
        "Reaction"
      ];
    };

    data = {
      "reaction.yml" = ./reaction.yml;
    };

    programs = {
      packages = [
        pkgs.reaction
      ];

      runtimes.shell.enable = true;
    };

    services = {
      components.reaction = {
        process = {
          command = pkgs.reaction;
          argv = [
            "start"
            "-c"
            "$XDG_CONFIG_HOME/reaction/reaction.yml"
          ];
          configData."reaction.yml" = {
            source = ./reaction.yml;
            path = "reaction/reaction.yml";
          };
          user = "root";
          preStart = ''
            mkdir -p /run/reaction
            # Cleanup lockfile in case of previous ungraceful shutdown
            rm -f /run/reaction/reaction.lock
          '';
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.reaction = {
            packages = [
              pkgs.bash
              pkgs.coreutils
              pkgs.reaction
            ];
          };
        };

        nixos = {
          enable = true;
          packages = [
            pkgs.reaction
          ];
        };
      };
    };

    test = {
      programs.script = ''
        reaction --version
      '';

      services.script = ''
        # Helper to run reaction client commands either in VM or inside container
        run_reaction() {
          if command -v podman >/dev/null && podman ps | grep -q reaction; then
            podman exec reaction_reaction_1 ${lib.getExe pkgs.reaction} "$@"
          else
            ${lib.getExe pkgs.reaction} "$@"
          fi
        }

        # Wait until the daemon responds
        for _ in $(seq 1 120); do
          if run_reaction show >/dev/null 2>&1; then
            break
          fi
          sleep 1
        done

        # Validate config and test filter matching
        run_reaction test-config -c ${app.data."reaction.yml".path}
        run_reaction test-filter -c ${app.data."reaction.yml".path} app.auth_alert \
          "Failed login for alice from 192.0.2.10"

        # Trigger an alert action and verify it appears in active state
        run_reaction trigger app.auth_alert ip=192.0.2.10
        run_reaction show | grep -F "192.0.2.10" > /dev/null
        run_reaction flush
      '';
    };
  };
}
