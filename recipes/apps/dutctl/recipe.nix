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
      # The version of the JSON Schema of `dutagent/config.yaml`.
      derivation = pkgs.pkgsOriginal.dutctl.overrideAttrs (previousAttrs: {
        version = "1.0.0-beta.2-unstable-2026-11-24";
        src = previousAttrs.src.override {
          rev = "fc8942cbcfef528eab50d45358e6ecc3e498be51";
          hash = "sha256-tfHqqalGXqkxQE4h3TimbX5TGw7WOlqjt4ZrZXVfpWc=";
        };
        vendorHash = "sha256-QiKd6Lxb+oj6Z5om9nPJHSg2QDumyS5RlXfsXScnmLM=";
        # The test does not get the end of the input in the sandbox.
        checkFlags = previousAttrs.checkFlags or [ ] ++ [ "-skip=^TestTUITerminalPrintInRawConsole$" ];
      });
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

      The configuration includes some devices of the [example agent configuration](https://github.com/BlindspotSoftware/dutctl/blob/fc8942cbcfef528eab50d45358e6ecc3e498be51/pkg/module/demo/demo-example-cfg.yml): the device `agent`, which uses the wrap modules, and the simulated device `demo-board`, which uses the [demo modules](https://github.com/BlindspotSoftware/dutctl/blob/fc8942cbcfef528eab50d45358e6ecc3e498be51/pkg/module/demo/README.md).
      Provide your own YAML config to manage real hardware.

      #### Basic Usage

      First, start the agent service through one of the service runtimes.
      For instructions on how to do so, click the `Run` button on the top right of this page.

      Once the agent is up, verify that the device can connect to it:

      ```
      dutctl agent hello world
      ```

      If it's successful, you should receive: `Hello, world!`.

      Next, switch on the power of the simulated board, and attach to its serial console:

      ```
      dutctl demo-board power on
      dutctl demo-board console
      ```

      To exit the console, type `exit` or Ctrl-A x.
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
        value = 2024;
        description = "Port of the dutagent service.";
      };
    };

    services = {
      components.dutagent = {
        process.command = "${pkgs.dutctl}/bin/dutagent";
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
        process.configModule = {
          inputs = import ./_upstream/config-files.nix;
          # Some devices and commands of the example configuration of the
          # source, `pkg/module/demo/demo-example-cfg.yml`.
          modules = [
            {
              settings.devices = {
                agent = {
                  desc = "The agent itself as a device, with nothing attached to it.";
                  cmds = {
                    echo = {
                      desc = "Print the words you pass, as the module received them";
                      uses = [
                        {
                          module = "wrap-print";
                          passthrough = true;
                        }
                      ];
                    };
                    hello = {
                      desc = "Greet someone by name";
                      args = [
                        {
                          name = "who";
                          desc = "The name to greet";
                        }
                      ];
                      uses = [
                        {
                          module = "wrap-print";
                          args = [ "Hello, \${who}!" ];
                        }
                      ];
                    };
                    prompt = {
                      desc = "Answer a question in a line console";
                      uses = [ { module = "wrap-prompt"; } ];
                    };
                  };
                };
                demo-board = {
                  desc = "A simulated board with a power line, a flash with a write-protect line, and a serial console.";
                  cmds = {
                    power = {
                      desc = "Switch the board's power (on, off, toggle, cycle) or show it (status)";
                      uses = [
                        {
                          module = "demo-switch";
                          passthrough = true;
                          "with".line = "power";
                        }
                      ];
                    };
                    console = {
                      desc = "Attach to the board's serial console; exit or Ctrl-A x ends it";
                      uses = [ { module = "demo-console"; } ];
                    };
                    update = {
                      desc = "Write a firmware image to the flash and boot it";
                      args = [
                        {
                          name = "image";
                          desc = "The firmware image on your machine";
                        }
                      ];
                      uses = [
                        {
                          module = "wrap-print";
                          args = [ "Updating the board with \${image}." ];
                        }
                        {
                          module = "demo-switch";
                          args = [ "off" ];
                          "with".line = "power";
                        }
                        {
                          module = "demo-flash";
                          args = [
                            "write"
                            "\${image}"
                          ];
                        }
                        {
                          module = "demo-switch";
                          args = [ "on" ];
                          "with".line = "power";
                        }
                      ];
                    };
                  };
                };
              };
            }
          ];
          settings."dutagent/config.yaml" = [ "settings" ];
          schemas."dutagent/config.yaml" = lib.importJSON ./config.yaml.schema.json;
        };
        process.references.configFile = "https://github.com/BlindspotSoftware/dutctl/blob/main/docs/dutagent-config.md";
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
        dutctl list 2>/dev/null | grep -q demo-board && break
        [ "$i" -eq 10 ] && { echo "FAIL: agent timed out"; exit 1; }
        sleep 1
      done
      echo "PASS: agent ready"

      # verify a command of a wrap module
      dutctl agent hello world > hello.out
      grep -q "Hello, world!" hello.out
      echo "PASS: agent hello"

      # verify a command of a demo module
      dutctl demo-board power on
      dutctl demo-board power status | grep -q "The power line is on."
      echo "PASS: demo-board power"

      # verify the commands of the configuration
      dutctl demo-board | grep update
      dutctl demo-board update help | grep image
      echo "PASS: demo-board commands"
    '';
  };
}
