{
  config,
  forge-lib,
  pkgs,
  ...
}:

let
  app = config.apps.rrdnsd;
  port = toString app.parameters.port;
  usageSnippets = forge-lib.snippets.usage app;

  rrdnsdStart = pkgs.writeShellApplication {
    name = "rrdnsd-start";
    runtimeInputs = [ pkgs.rrdnsd ];
    text = ''
      export CONF="$XDG_CONFIG_HOME/rrdnsd.json"
      exec rrdnsd
    '';
  };
in
{
  apps.rrdnsd = {
    displayName = "rrdnsd";
    description = "Distributed monitoring for round-robin DNS load balancing and high availability.";
    longDescription = ''
      rrdnsd monitors the HTTP/HTTPS reachability of service endpoints and
      updates round-robin DNS records via nsupdate, knsupdate, or custom
      scripts when endpoints go up or down, optionally using a multi-node
      quorum protocol.
    '';

    categories = with forge-lib.categories; [
      Monitor
      Network
    ];

    usage = ''
      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      Then open
      [http://localhost:${toString app.services.components.rrdnsd.endpoints.web.forwardedPort}/dash](http://localhost:${toString app.services.components.rrdnsd.endpoints.web.forwardedPort}/dash)
      to view the monitoring dashboard, or query the HTTP API at
      `/api/v0/list_endpoints` and `/api/v0/update_endpoints`.

      ${usageSnippets.see-docs}

      There is a hosted [live demo](https://demo.rrdnsd.eu/dash).
    '';

    links = {
      docs = "https://codeberg.org/FedericoCeratto/rrdnsd/src/branch/main/README.adoc";
      source = "https://codeberg.org/FedericoCeratto/rrdnsd";
      website = "https://rrdnsd.eu";
    };

    ngi.grants = {
      Core = [
        "rrdnsd"
      ];
    };

    parameters = {
      port = {
        value = 3333;
        description = "Port of the rrdnsd HTTP API and dashboard.";
      };
    };

    services = {
      components.rrdnsd = {
        process = {
          command = rrdnsdStart;
          configData."rrdnsd.json" = {
            source = ./rrdnsd.json;
            path = "rrdnsd.json";
            parameters = [ "port" ];
          };
        };
        endpoints = {
          web = {
            port = app.parameters.port;
          };
        };
      };

      runtimes.container.enable = true;
      runtimes.nixos.enable = true;
    };

    test.services.script = ''
      curl="curl --retry 10 --retry-max-time 60 --retry-all-errors"
      $curl -fsS "http://localhost:${port}/health" -o health.txt
      grep -qx "ok" health.txt

      $curl -fsS "http://localhost:${port}/dash" -o dash.html
      grep -q "rrdnsd" dash.html

      $curl -fsS "http://localhost:${port}/api/v0/list_endpoints" -o endpoints.json
      grep -q "{" endpoints.json
    '';
  };
}
