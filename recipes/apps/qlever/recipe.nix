{
  forge-lib,
  config,
  pkgs,
  apps,
  ...
}:
let
  app = config.apps.qlever;
in
{
  pkgs.qlever = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.qlever;
    };
  };

  pkgs.qlever-control = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.qlever-control;
    };
  };

  apps.qlever = {
    displayName = "QLever";
    description = "Web-based user interface for QLever SPARQL engine.";
    categories = with forge-lib.categories; [ Development ];
    usage = ''
      By default, the Olympics dataset is downloaded and indexed on startup.
      To use a different dataset, choose one from the [available use cases](https://docs.qlever.dev/use-cases) and update your `./Qleverfile` accordingly.

      Once indexing is complete, open the UI in your browser at [http://localhost:${toString app.services.components.qlever-ui.endpoints.web.forwardedPort}](http://localhost:${toString app.services.components.qlever-ui.endpoints.web.forwardedPort}) and run the following query:

      ```sparql
      SELECT * WHERE { ?s ?p ?o } LIMIT 10
      ```

      If everything is working, results will appear below the input field.

    '';

    links = {
      website = "https://github.com/ad-freiburg/qlever";
      docs = "https://docs.qlever.dev";
      source = "https://github.com/ad-freiburg/qlever";
    };

    ngi.grants = {
      Commons = [
        "QLever-similarity"
      ];
    };

    parameters = {
      port = {
        value = 8080;
        description = "Port of the QLever web interface.";
      };
      serverPort = {
        value = 7019;
        description = "Port of the QLever SPARQL server.";
      };
    };

    services = {
      components.qlever-ui = {
        process = {
          command = pkgs.qlever-ui;

          argv = [
            "--bind=0.0.0.0:${toString app.parameters.port}"
          ];

          environment = {
            DJANGO_SETTINGS_MODULE = "qlever.settings";
            QLEVERUI_DATABASE_URL = "sqlite:////var/lib/qlever-ui/db/qleverui.sqlite3";
          };

          preStart = ''
            qlever-ui-manage makemigrations --merge && qlever-ui-manage migrate
          '';

          packages = with pkgs; [
            qlever-ui
            subversion
          ];
        };

        endpoints = {
          web = {
            port = app.parameters.port;
          };
        };

        dependsOn = [
          "qlever-server"
        ];
      };

      components.qlever-server = {
        process = {
          configData."qleverfile" = {
            source = ./Qleverfile;
            path = "Qleverfile";
            parameters = [ "serverPort" ];
            secrets = [ "access-token" ];
          };

          configData."service-data" = {
            source = "${pkgs.qlever-olympics-rdf-data}/olympics.nt";
            path = "olympics.nt";
          };

          command = pkgs.qlever-control;

          argv = [
            "--qleverfile"
            "$XDG_CONFIG_HOME/Qleverfile"
            "start"
            "--run-in-foreground"
          ];

          preStart = ''
            WORKDIR=/var/lib/qlever-server

            echo "Fetching and indexing data ..."
            install -D ''$XDG_CONFIG_HOME/olympics.nt "$WORKDIR"/olympics.nt
            qlever --qleverfile ''$XDG_CONFIG_HOME/Qleverfile index --overwrite-existing
          '';

          packages = with pkgs; [
            coreutils # `install` in `preStart`
            curl
            qlever
            qlever-control
            unzip
          ];
        };

        secrets.access-token = {
          value = "olympics_7643543846";
          description = "Access token for the administrative operations of the QLever server.";
        };

        endpoints = {
          api = {
            port = app.parameters.serverPort;
          };
        };
      };

      runtimes = {
        container = {
          enable = true;
          components.qlever-ui = {
            setup =
              # bash
              ''
                WORKDIR=/var/lib/qlever-ui

                # only copy db on first run so we don't overwrite it
                if [ ! -d "$WORKDIR/db" ]; then
                  rsync -a --no-owner --no-group --chmod=u=rwX,g=rwX,o=rX ${pkgs.qlever-ui}/opt/db "$WORKDIR"
                fi

                rsync -a --no-owner --no-group --chmod=u=rwX,go=rX --exclude='/db/' ${pkgs.qlever-ui}/opt/ "$WORKDIR"
              '';
            packages = with pkgs; [
              rsync # required by setup
            ];
          };

          components.qlever-server = {
            packages = with pkgs; [
              bash # required by qlever index
              coreutils # required by qlever index
            ];
          };
        };

        nixos = {
          enable = true;
          setup = apps.qlever.services.runtimes.container.components.qlever-ui.setup;
          packages = with pkgs; [
            rsync # required by setup
          ];
        };
      };
    };

    test.services = {
      nixosConfig.virtualisation.memorySize = 4096;
      script = ''
        curl="curl --retry 40 --retry-max-time 240 --retry-all-errors"

        sleep 30

        # UI accessible
        $curl --location localhost:${toString app.parameters.port} | grep -i "qlever"

        sleep 30

        # query indexed data
        result=$($curl -s localhost:${toString app.parameters.serverPort} \
          -H "Accept: text/tab-separated-values" \
          --data-urlencode "query=SELECT * WHERE { ?s ?p ?o } LIMIT 10")
        echo "$result"
        test "$(printf '%s\n' "$result" | wc -l)" -eq 11
      '';
    };
  };
}
