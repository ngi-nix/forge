{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}:

let
  app = config.apps.dutctl;
in
{
  pkgs.dutctl = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.dutctl;
    };
  };
  apps.dutctl = {
    displayName = "DUT Control";
    description = "Unified device management for open firmware development.";
    categories = with forge-lib.categories; [
      CI-CD
      Development
      Firmware
    ];

    usage = ''
      DUT Control is a tool that provides a unified interface to interact with development boards and test fixtures across platforms.

      #### Components

      - **dutagent**: Service daemon that manages physical devices (default port: ${toString app.parameters.port})
      - **dutctl**: CLI client for interacting with agents
      - **dutserver**: Central proxy for multi-agent setups (experimental)

      #### Test devices

      The [example agent configuration](https://github.com/BlindspotSoftware/dutctl/blob/710bbcd16264e62af932698a229f9be2f83f6286/contrib/dutagent-cfg-example.yaml) includes three simulated devices (device1, device2, device3) using [dummy modules](https://github.com/BlindspotSoftware/dutctl/blob/710bbcd16264e62af932698a229f9be2f83f6286/pkg/module/dummy/README.md).
      Provide your own YAML config to manage real hardware.

      #### Basic Usage

      First, start the agent service through one of the service runtimes.
      For instructions on how to do so, click the `Run` button on the top right of this page.

      Once the agent is up, verify that the device can connect to it:

      ```
      dutctl device1 status
      ```

      If it's successful, you should receive: `Hello from dummy status module`.

      Next, start the console repeat mode:

      ```
      dutctl device2 repeat
      ```

      Each word you type should be echoes back into the terminal.
      To exit, type 2 words.
    '';

    links = {
      docs = "https://github.com/BlindspotSoftware/dutctl/blob/main/docs/README.md";
      source = "https://github.com/BlindspotSoftware/dutctl";
      website = "https://github.com/BlindspotSoftware/dutctl";
    };

    ngi.grants = {
      Entrust = [ "DUT-Control" ];
    };

    programs = {
      packages = [
        pkgs.dutctl
      ];

      runtimes.shell.enable = true;
    };

    parameters = {
      port = {
        value = 1024;
        description = "Port of the dutagent service.";
      };
    };

    services = {
      components.dutagent = {
        process.command = "${pkgs.dutctl}/bin/dutagent";
        # Run `usage-spec flag dutctl dutagent cmds/dutagent/dutagent.go 'fs.Parse(args[1:])' fs ''` in this directory after an update of the
        # package. The command writes the usage spec of the package.
        process.usageSpec = lib.importJSON ./dutagent.usage.json;
        process.argv = [
          "-a" # address
          "0.0.0.0:${toString app.parameters.port}"
          "-c" # path to config
          "$XDG_CONFIG_HOME/dutagent/config.yaml"
        ];
        endpoints = {
          rpc = {
            port = app.parameters.port;
            appProtocol = "connect-rpc";
          };
        };
        process.configData."dutagent/config.yaml" = {
          source = ./dutagent-cfg-example.yaml;
          path = "dutagent/config.yaml";
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.dutagent.packages = [
            pkgs.bash # for entering the container
            pkgs.dutctl
          ];
        };

        nixos = {
          enable = true;
          packages = [
            pkgs.dutctl
          ];
        };
      };
    };

    test.services.script = ''
      dutctl() { command dutctl -s localhost:${toString app.parameters.port} "$@"; }

      # wait for agent to become ready
      for i in $(seq 1 10); do
        dutctl list 2>/dev/null | grep -q device1 && break
        [ "$i" -eq 10 ] && { echo "FAIL: agent timed out"; exit 1; }
        sleep 1
      done
      echo "PASS: agent ready"

      # verify device status
      dutctl device1 status > status.out
      grep -q "Hello from dummy status module" status.out
      echo "PASS: device1 status"
    '';
  };
}
