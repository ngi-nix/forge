{
  forge-lib,
  lib,
  config,
  pkgs,
  ...
}:
let
  app = config.apps.wax-server;

  # The Yjs websocket port is hard-coded in the server
  # (`packages/server/startWebSocketServer.js`), so it cannot be a parameter.
  yjsPort = 3333;

  s3Port = 8333;

  # Wax seeds its page templates by cloning one repository per template.
  # The upstream locations live on gitlab.coko.foundation,
  # which no longer resolves; the same repositories are mirrored on GitHub.
  # Fetch them at build time and seed from the local copies,
  # so the boot does not need network access (the NixOS test machine has none).
  templateSrc =
    name: rev: hash:
    pkgs.fetchzip {
      url = "https://github.com/Coko-Foundation/ketty-template-${name}/archive/${rev}.tar.gz";
      inherit hash;
    };

  templates = {
    vanilla =
      templateSrc "vanilla" "d3c62686c2108e66dbd19e9e462f4ffaac4508e1"
        "sha256-CYv71Kwj6FwQWCFiaPiznbycHOxuFW2axb/mbAjCh44=";
    significa =
      templateSrc "significa" "9429b2d44790bfaa5164f7e3b468be10573fcb7b"
        "sha256-S6FPwSDKfwDq0n2T7JIKwUFnkgOtnOByt0R28fI/1iM=";
    bikini =
      templateSrc "bikini" "49bacdafd6b7134386f17d091af1e7f465fafd06"
        "sha256-iWaAJUh+gPI6ftwmD+lRFkjyBL8wsk3sWlsa66eyDC0=";
  };

  # Port of the stub that stands in for the export microservices that are not
  # packaged (pandoc, xsweet, epubchecker, flax, icml). PDF rendering is served
  # by the real `pagedjs` component below; the stub answers the remaining
  # services with 503 and a message instead of leaving requests to hang on a
  # closed port.
  microservicesPort = 5001;

  # Port and credentials of the real Paged.js service (the other export services
  # are not packaged and stay on the stub).
  pagedjsPort = 3003;
  # the service stores the client id as a uuid
  pagedjsClientId = "59a3392b-0c4f-4318-bbe2-f86eff6d3de4";
  pagedjsClientSecret = "wax-pagedjs-secret";

  pagedjsService = {
    SERVICE_PAGEDJS_CLIENT_ID = pagedjsClientId;
    SERVICE_PAGEDJS_SECRET = pagedjsClientSecret;
    SERVICE_PAGEDJS_URL = "http://127.0.0.1:${toString pagedjsPort}";
  };

  microservicesStub = pkgs.writeText "wax-microservices-stub.js" ''
    const http = require('http')
    const port = Number(process.env.PORT || 5001)
    http
      .createServer((req, res) => {
        res.writeHead(503, { 'content-type': 'application/json' })
        res.end(
          JSON.stringify({
            msg: 'This export is unavailable: the Wax microservice that renders it (pandoc, xsweet, epubchecker, flax or icml) is not part of this deployment.',
          }),
        )
      })
      .listen(port, '127.0.0.1')
  '';

  # Dummy credentials for the export services (epubcheck, pandoc, ...).
  # They are only contacted when exporting a document,
  # but the configuration schema rejects the whole `SERVICE_` key
  # when any of them is missing.
  exportService = name: {
    "SERVICE_${name}_CLIENT_ID" = "wax-server";
    "SERVICE_${name}_SECRET" = "wax-server";
    "SERVICE_${name}_URL" = "http://127.0.0.1:${toString microservicesPort}";
  };
in
{
  pkgs.wax-server = {
    maintainers = with lib.maintainers; [ themadbit ];
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.callPackage ../../_nixpkgs/wax-server.nix { };
    };
  };

  pkgs.pagedjs-microservice = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.callPackage ../../_nixpkgs/pagedjs-microservice.nix { };
    };
  };

  pkgs.wax-client = {
    maintainers = with lib.maintainers; [ themadbit ];
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.callPackage ../../_nixpkgs/wax-client.nix { };
    };
  };

  apps.wax-server = {
    displayName = "Wax server";
    description = "Server for the Wax collaborative document editor.";

    categories = with forge-lib.categories; [
      Office
    ];

    usage = ''
      Wax is a web-based document editor: the `wax-client` frontend
      talks to the `wax-server` API
      (GraphQL over HTTP on port ${toString app.parameters.port},
      Yjs collaboration over websocket on port ${toString yjsPort})
      and keeps its documents in PostgreSQL.
      Uploads go to an S3-compatible store,
      which this app runs locally as SeaweedFS.
      PDF previews and exports are rendered by the `pagedjs` microservice
      on port ${toString pagedjsPort}, which this app also runs.

      Run the whole stack in a VM, persisting in `./wax-server.qcow2`:

      ```bash
      nix run .#apps.wax-server.vm
      ```

      Then open the editor at
      <http://localhost:${toString app.services.components.wax-client.endpoints.web.forwardedPort}>.

      The VM contains the whole stack: PostgreSQL with pgvector, SeaweedFS as the S3 store,
      wax-server (API on ${toString app.parameters.port}, Yjs on ${toString yjsPort}),
      the bundled wax-client on ${toString app.parameters.clientPort} and pagedjs
      on ${toString pagedjsPort}.

      The `program` and `shell` runtimes only provide the server binary and the
      client, not the database, the object store or pagedjs, so they give a
      server that cannot serve the editor; use the VM for a working stack.

      #### Administrator

      In the VM and the container the admin account is seeded on first boot:

      - **Username:** `admin`
      - **Email:** `admin@example.com`
      - **Password:** `password`, set by `secrets.adminPassword`

      #### Configuration

      Everything else is set in
      `apps.wax-server.services.components.wax-server.process.environment`.
      The database (`wax`/`wax` on `127.0.0.1:5432`) and the S3 credentials
      (`wax` on port ${toString s3Port}, bucket `uploads`) are development
      defaults, change them before exposing the service.

      The page templates (`vanilla`, `significa`, `bikini`) are fetched by Nix
      and seeded from those local copies, so the first boot needs no network
      access and does not depend on `gitlab.coko.foundation`.

      #### Client

      The editor frontend is a static bundle served by the `wax-client`
      component on port ${toString app.parameters.clientPort};
      there is no separate app for it.

      #### Limitations

      Editing, collaboration, file uploads, PDF previews and PDF export work.
      The other export formats (EPUB, ICML, pandoc, xsweet, flax) need
      microservices that are not packaged here:
      instead a stub return an error message.
      Point the corresponding `SERVICE_*_URL` variables
      at running services to enable them.
    '';

    links = {
      website = "https://wax.dev";
      source = "https://github.com/Wax-Platform/Wax";
    };

    icon = ./icon.svg;
    ngi.grants = {
      Core = [ "Wax" ];
    };

    parameters = {
      port = {
        value = 5000;
        description = "Port of the Wax server HTTP and GraphQL API.";
      };
      clientPort = {
        value = 8888;
        description = "Port of the Wax client web interface.";
      };
    };

    programs = {
      mainPackage = pkgs.wax-server;
      packages = [
        pkgs.wax-server
        pkgs.wax-client
        pkgs.static-web-server
      ];
      runtimes.program.enable = true;
      runtimes.shell.enable = true;
    };

    services = {
      components = {
        s3 = {
          process = {
            command = pkgs.seaweedfs;
            argv = [
              "server"
              # `weed server` refuses to start when the data directory
              # does not exist yet, and only the component's state dir is created for us.
              "-dir"
              app.services.components.s3.process.stateDir
              "-ip"
              "127.0.0.1"
              # Wax hands exports to the browser as presigned URLs pointing at
              # `S3_URL` (127.0.0.1:<s3Port>), so the S3 gateway has to listen
              # on more than loopback for the forwarded port to reach it.
              "-s3.ip.bind"
              "0.0.0.0"
              "-s3"
              "-s3.port"
              (toString s3Port)
              "-master.port"
              "9333"
              "-volume.port"
              "8080"
              "-filer.port"
              "8889"
            ];
            # `weed shell` talks to the master, which is needed to create the
            # bucket before the server starts.
            packages = [ pkgs.seaweedfs ];
          };

          healthcheck = {
            enable = true;
            # Ensure `dependsOn = [ "s3" ]` wait for the `s3.service` to be responsive.
            test = [
              "${pkgs.bash}/bin/bash"
              "-c"
              "echo 's3.bucket.list' | ${lib.getExe pkgs.seaweedfs} shell -master=127.0.0.1:9333"
            ];
            packages = [ pkgs.seaweedfs ];
            interval = "1s";
            timeout = "5s";
            startPeriod = "1s";
            retries = 60;
          };

          # Exports are handed to the browser as presigned S3 URLs
          # (`http://<S3_URL>/uploads/<file>`), so the store itself has to be
          # reachable from wherever the client runs.
          endpoints.s3.port = s3Port;
        };

        microservices = {
          process = {
            command = pkgs.writeShellScriptBin "microservices-stub" ''
              exec ${lib.getExe pkgs.nodejs_22} ${microservicesStub}
            '';
            environment.PORT = microservicesPort;
            packages = [ pkgs.nodejs_22 ];
          };
        };

        pagedjs = {
          # `coko-server` resolves its components and writes `./tmp` relative to
          # the working directory, so lay the package out in the state dir the
          # same way the Wax server does.
          process.preStart = ''
            # `--no-dereference` keeps the farm idempotent: plain `ln --force`
            # follows an existing link and tries to create the entry inside the
            # read-only store directory instead of replacing the link.
            for entry in ${pkgs.pagedjs-microservice}/lib/pagedjs/*; do
              ln --symbolic --force --no-dereference "$entry" "$PWD/$(basename "$entry")"
            done
          '';
          process.command = pkgs.pagedjs-microservice;
          process.environment = {
            NODE_ENV = "production";
            SERVER_PORT = pagedjsPort;
            SERVER_URL = "http://127.0.0.1:${toString pagedjsPort}";
            SECRET = "pagedjs-development-secret";
            # Runs from the state dir, so point node-config at the packaged config
            NODE_CONFIG_DIR = "${pkgs.pagedjs-microservice}/lib/pagedjs/config";

            POSTGRES_HOST = "127.0.0.1";
            POSTGRES_PORT = 5432;
            POSTGRES_DB = "pagedjs";
            POSTGRES_USER = "pagedjs";
            POSTGRES_PASSWORD = "pagedjs";

            CLIENT_ID = pagedjsClientId;
            CLIENT_SECRET = pagedjsClientSecret;
          };
          process.packages = [
            pkgs.chromium
            pkgs.ghostscript
          ];

          healthcheck = {
            enable = true;
            test = [
              "curl"
              "-fsS"
              "http://localhost:${toString pagedjsPort}/healthcheck"
            ];
            packages = [ pkgs.curl ];
            interval = "3s";
            timeout = "10s";
            startPeriod = "10s";
            retries = 30;
          };

          endpoints.web.port = pagedjsPort;
        };

        wax-server = {
          dependsOn = [
            "s3"
            "microservices"
          ];
          secrets.adminPassword = {
            value = "password";
            description = "Admin password.";
            environment = "ADMIN_PASSWORD";
          };
          secrets.secret = {
            value = "secret";
            description = "Wax secret.";
            environment = "SECRET";
          };

          process = {
            command = lib.getExe pkgs.wax-server;
            environment = {
              NODE_ENV = "production";
              JAVA_HOME = "${pkgs.openjdk11}/lib/openjdk";

              # Wax seeds its page templates by cloning them from gitlab.coko.foundation,
              # which no longer resolves. The template list below points at the
              # copies fetched by Nix instead, and the package patches the seeding
              # task to copy them rather than clone them, so the task can stay.
              NODE_CONFIG_DIR = "${pkgs.runCommand "wax-server-config" { } ''
                mkdir -p $out

                cat >$out/default.js <<EOF
                const base = require('${pkgs.wax-server}/lib/node_modules/server/config/default.js')

                // The packaged config points at gitlab.coko.foundation, which no
                // longer resolves. These are the same template repositories,
                // fetched at build time and seeded from the local copy.
                module.exports = {
                  ...base,
                  templates: [
                    {
                      label: 'vanilla',
                      url: '${templates.vanilla}',
                      assetsRoot: 'dist',
                      default: true,
                      supportedNoteTypes: ['chapterEnd'],
                    },
                    {
                      label: 'significa',
                      url: '${templates.significa}',
                      assetsRoot: 'dist',
                      supportedNoteTypes: ['chapterEnd'],
                    },
                    {
                      label: 'bikini',
                      url: '${templates.bikini}',
                      assetsRoot: 'dist',
                      supportedNoteTypes: ['chapterEnd'],
                    },
                  ],
                }
                EOF

                cat >$out/custom-environment-variables.js <<EOF
                module.exports = require('${pkgs.wax-server}/lib/node_modules/server/config/custom-environment-variables.js')
                EOF
                  
              ''}";

              SERVER_PORT = app.parameters.port;
              SERVER_URL = "http://localhost:${toString app.parameters.port}";
              # The collaboration websocket (Yjs) is the one hard-coded to 3333 in the server
              # and it is also where the client connects,
              # so both sides must name that port.
              WEBSOCKET_SERVER_URL = "ws://localhost:${toString yjsPort}";
              # Must match the browser origin exactly, both GraphQL and the
              # language files are CORS checked.
              CLIENT_URL = "http://localhost:${toString app.parameters.clientPort}";

              POSTGRES_HOST = "127.0.0.1";
              POSTGRES_PORT = 5432;
              POSTGRES_DB = "wax";
              POSTGRES_USER = "wax";
              POSTGRES_PASSWORD = "wax";

              ADMIN_USERNAME = "admin";
              ADMIN_GIVEN_NAME = "Wax";
              ADMIN_SURNAME = "Admin";
              ADMIN_EMAIL = "admin@example.com";
              MAILER_SENDER = "dev@example.com";

              S3_URL = "http://127.0.0.1:${toString s3Port}";
              S3_FORCE_PATH_STYLE = "true";
              S3_ACCESS_KEY_ID = "wax";
              S3_SECRET_ACCESS_KEY = "wax-development-secret";
              S3_BUCKET = "uploads";

              WAX_FLAVOUR = "VANILLA";
              # `podTeams` is the only team set defining the `owner` role
              # that the admin seed requires, so the POD features must be on.
              FEATURE_POD = "true";
              FEATURE_UPLOAD_DOCX_FILES = "true";
              FEATURE_BOOK_STRUCTURE = "false";

            }
            // exportService "EPUB_CHECKER"
            // exportService "ICML"
            // exportService "XSWEET"
            // exportService "PANDOC"
            // exportService "FLAX"
            // pagedjsService;

            preStart = lib.concatStringsSep "\n" [
              # The server resolves its own modules through the working directory
              # and writes `./tmp`, so lay out the package in the `stateDir`
              # (`--no-dereference`: on restart, plain `ln --force` would follow
              # the existing links into the read-only store and fail).
              ''
                for entry in ${pkgs.wax-server}/lib/node_modules/server/*; do
                  ln --symbolic --force --no-dereference "$entry" "${app.services.components.wax-server.process.stateDir}/$(basename "$entry")"
                done
              ''
              ''
                if ! ${lib.getExe pkgs.seaweedfs} shell -master=127.0.0.1:9333 <<<'s3.bucket.list' | grep -q uploads; then
                  ${lib.getExe pkgs.seaweedfs} shell -master=127.0.0.1:9333 <<<'s3.bucket.create -name uploads'
                fi
              ''
            ];

            packages = [
              pkgs.seaweedfs
              pkgs.curl
              # `git`/`cacert` are not needed by the start-up seeding (the
              # package patches it to copy the templates Nix fetched), but the
              # template controller clones a repository when a user adds a
              # template from a git URL at runtime.
              pkgs.git
              pkgs.cacert
              pkgs.nodejs_22
              pkgs.imagemagick
              pkgs.potrace
            ];
          };

          healthcheck = {
            enable = true;
            test = [
              "curl"
              "-fsS"
              "-X"
              "POST"
              "-H"
              "content-type: application/json"
              "--data"
              "{\"query\":\"{ __typename }\"}"
              "http://localhost:${toString app.parameters.port}/graphql"
            ];
            packages = [ pkgs.curl ];
            interval = "5s";
            timeout = "10s";
            startPeriod = "60s";
            retries = 30;
          };

          endpoints = {
            web.port = app.parameters.port;
            yjs.port = yjsPort;
          };
        };

        wax-client = {
          dependsOn = [ "wax-server" ];
          process = {
            # The client is a static bundle: copy it into the writable state
            # directory so that `env.sh` can write `env.js` next to it.
            command = pkgs.writeShellScriptBin "wax-client" ''
              set -eu
              rm -rf _build
              cp --no-preserve=mode -r ${pkgs.wax-client}/lib/wax-client/_build .

              # env.js is generated per start but its URL never changes, and
              # static-web-server advertises it as cacheable for a year, so a
              # restarted (or rebuilt) VM would keep using the URLs the browser
              # cached the first time. Bust it on every start.
              ${pkgs.gnused}/bin/sed --in-place \
                "s|src=\"/env.js\"|src=\"/env.js?v=$(date +%s)\"|" _build/index.html

              SERVER_URL="http://localhost:${toString app.parameters.port}" \
              WEBSOCKET_SERVER_URL="ws://localhost:${toString yjsPort}" \
              YJS_WEBSOCKET_SERVER_URL="ws://localhost:${toString yjsPort}" \
              sh ${pkgs.wax-client}/lib/wax-client/env.sh

              exec ${lib.getExe pkgs.static-web-server} \
                --port ${toString app.parameters.clientPort} \
                --root _build \
                --page-fallback _build/index.html \
                --cache-control-headers false
            '';
            packages = [
              pkgs.bash
              pkgs.coreutils
              pkgs.wax-client
              pkgs.static-web-server
            ];
          };
          endpoints.web.port = app.parameters.clientPort;
        };
      };

      resources.database = {
        nixosConfig = {
          services.postgresql = {
            enable = true;
            enableTCPIP = true;
            # Wax migrations install the `vector` extension.
            extensions = ps: [ ps.pgvector ];
            authentication = ''
              local all all trust
              host all all 127.0.0.1/32 trust
              host all all ::1/128 trust
            '';
            ensureDatabases = [
              "wax"
              "pagedjs"
            ];
            ensureUsers = [
              {
                name = "wax";
                ensureDBOwnership = true;
              }
              {
                name = "pagedjs";
                ensureDBOwnership = true;
              }
            ];
          };
        };
      };

      runtimes.nixos = {
        enable = true;
        packages = [
          pkgs.wax-server
          pkgs.wax-client
          pkgs.seaweedfs
        ];
        nixosConfig = {
          # `CREATE EXTENSION` needs a superuser while the app's migrations run
          # as the `wax` role, so install it from the unit that has just created
          # the database (`postgresql-setup` runs after `postgresql.service` and
          # applies `ensureDatabases`/`ensureUsers` as `postgres`).
          systemd.services.postgresql-setup.postStart = lib.mkAfter ''
            psql -d ${lib.escapeShellArg app.services.components.wax-server.process.environment.POSTGRES_DB} -c 'CREATE EXTENSION IF NOT EXISTS vector'
          '';
        };
      };
    };

    test.services = {
      packages = [
        pkgs.curl
        pkgs.wax-client
      ];

      script = lib.concatStringsSep "\n" [
        ''
          curl() {
            ${lib.getExe pkgs.curl} \
              --silent --fail --show-error \
              --retry 20 --retry-delay 3 --retry-max-time 300 --retry-all-errors \
              "$@"
          }
        ''

        # The seeded admin can authenticate.
        ''
          curl -X POST http://localhost:${toString app.parameters.port}/graphql \
            -H 'content-type: application/json' \
            --data '{"query":"mutation { login(input: { username: \"admin\", password: \"password\" }) { token } }"}' |
            grep -q '"token":"'
        ''

        # A websocket connection with an unusable token must be rejected without
        # taking the API down: the upstream listener is `async` with no catch,
        # and an unhandled rejection terminates the process on Node >= 15.
        ''
          ${lib.getExe pkgs.curl} --silent --include --max-time 5 \
            -H 'Connection: Upgrade' \
            -H 'Upgrade: websocket' \
            -H 'Sec-WebSocket-Version: 13' \
            -H 'Sec-WebSocket-Key: x3JJHMbDL1EzLkh9GBhXDw==' \
            "http://localhost:${toString yjsPort}/?token=garbage" >/dev/null || true
          sleep 3
          curl -X POST http://localhost:${toString app.parameters.port}/graphql \
            -H 'content-type: application/json' \
            --data '{"query":"{ currentUser { id } }"}' |
          grep -q '"currentUser"'
        ''
      ];
    };
  };
}
