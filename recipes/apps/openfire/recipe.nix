{
  config,
  pkgs,
  forge-lib,
  lib,
  ...
}:
let
  app = config.apps.openfire;
  component = app.services.components.openfire;

  # The server package, bound here because the module below is evaluated with the
  # package set of the deployment, where the package of this recipe does not exist.
  server = pkgs.openfire;
in
{
  pkgs.openfire-unwrapped = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.callPackage ../../_nixpkgs/openfire-unwrapped.nix { };
    };
  };

  pkgs.openfire-rest-api = {
    build.builders.identity = {
      enable = true;
      derivation = (pkgs.pkgsOriginal.callPackage ../../_nixpkgs/openfire-plugins.nix { }).rest-api;
    };
  };

  pkgs.openfire-galene = {
    build.builders.identity = {
      enable = true;
      derivation = (pkgs.pkgsOriginal.callPackage ../../_nixpkgs/openfire-plugins.nix { }).galene;
    };
  };

  pkgs.openfire = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.callPackage ../../_nixpkgs/openfire.nix {
        inherit (pkgs) openfire-unwrapped;
      };
    };
  };

  apps.openfire = {
    displayName = "Openfire";
    description = "Real-time collaboration server based on the XMPP protocol.";
    longDescription = ''
      Openfire is a real-time collaboration (RTC) server
      based upon the XMPP protocol (also called Jabber).
    '';
    categories = with forge-lib.categories; [ Chat ];
    maintainers = with lib.maintainers; [ ngi-team ];

    links = {
      website = "https://www.igniterealtime.org/projects/openfire/";
      source = "https://github.com/igniterealtime/Openfire";
      docs = "https://download.igniterealtime.org/openfire/docs/latest/documentation/";
    };

    ngi.grants = {
      Core = [
        "Openfire-IPv6"
        "Openfire-Connectivity"
      ];
    };

    usage = ''
      Openfire provides an XMPP server with an administration console.

      ##### Administration

      Open the administration console and log in as `admin`:

      - Admin console: [http://localhost:${toString component.endpoints.admin.forwardedPort}](http://localhost:${toString component.endpoints.admin.forwardedPort})
      - Admin password: the value of the `admin-password` secret,
        which is `${component.secrets.admin-password.value}` in the NixOS VM and in tests,
        and a random value generated on first boot
        in a NixOS deployment (see `forge.apps.openfire.secrets.openfire.admin-password`).

      The REST API is available under
      `http://localhost:${toString component.endpoints.admin.forwardedPort}/plugins/restapi/v1`
      and is authenticated with the administrator credentials.

      ##### XMPP clients

      Connect a client to `localhost:${toString component.endpoints.client.forwardedPort}`
      (client-to-server connection) with the XMPP domain `localhost`.

      ##### Configuration

      The server is configured in `forge.apps.openfire.settings`,
      with defaults coming from the options of the module.

      ##### Upgrades

      Each version of the package has its own state directory:
      `/var/lib/openfire/''${version}`.
    '';

    # Currently this only list as parameters settings that the recipe needs
    # to build the endpoints of the component.
    # The rest of the configuration is in `forge.apps.openfire.settings`.
    parameters = {
      adminPort = {
        value = 9090;
        description = "Port of the insecure administration console.";
      };
      adminSecurePort = {
        value = 9091;
        description = "Port of the secure administration console.";
      };
      clientPort = {
        value = 5222;
        description = "Port of the XMPP client-to-server connection.";
      };
    };

    services = {
      components.openfire = {
        process = {
          user = "non-privileged";
          # One directory per version of the server, so that the state of a version
          # is never touched by another one.
          stateDir = "/var/lib/openfire/${server.version}";
          command = "${component.process.stateDir}/bin/openfire.sh";
          environment.OPENFIRE_HOME = component.process.stateDir;
          packages = [
            pkgs.coreutils
            pkgs.gnugrep
            pkgs.gnused
          ];
          # The tree of the installation is derived from the package
          # and is reconciled on every start,
          # while the files that carry the server state are created once per version
          # and then left under the responsibility of openfire.
          preStart = lib.concatStringsSep "\n" (
            [
              # Link the read-only tree of the package into the state directory,
              # and seed the state files from the package when they do not exist yet.
              ''
                stateDir=${component.process.stateDir}
                stateConfig=$stateDir/conf/openfire.xml
                package=${server}/opt

                umask 077
                mkdir --parents "$stateDir/conf" "$stateDir/plugins" "$stateDir/resources/security"
              ''

              # Note that the flag of the first-time setup, which Openfire writes into
              # the configuration once it ran, is kept when the previous configuration has it,
              # and the element that describes the setup is dropped with it;
              # a fresh state directory has neither.
              #
              # `installConfiguration` calls `pkgs.replace-secret` directly
              # instead of declaring `process.configData."openfire.xml".secrets`:
              # because this document is not a template:
              # it's generated by the module from `forge.apps.openfire.settings`,
              # i.e. after the recipe has been evaluated and with a value the recipe cannot see.
              ''
                installConfiguration() {
                  install --mode=600 "$OPENFIRE_DOCUMENT" "$stateConfig.new"
                  ${pkgs.replace-secret}/bin/replace-secret __admin-password__ \
                    "$CREDENTIALS_DIRECTORY"/admin-password "$stateConfig.new"
                  ${pkgs.replace-secret}/bin/replace-secret __encryption-key__ \
                    "$CREDENTIALS_DIRECTORY"/encryption-key "$stateConfig.new"
                  if grep -q "<setup>true</setup>" "$stateConfig"; then
                    sed --in-place \
                      --expression '/<autosetup>/,/<\/autosetup>/d' \
                      --expression 's|</jive>|  <setup>true</setup>\n</jive>|' \
                      "$stateConfig.new"
                  fi
                  mv "$stateConfig.new" "$stateConfig"
                }
              ''
              # Unfortunately Openfire resolves its state directory
              # relative to a single home (see `JiveGlobals.getHomePath()`),
              # so the files the server writes have to sit
              # in the same tree as the files it only reads.
              # Upstream's Debian package has to do something similar.
              ''
                for entry in bin lib; do
                  ln -sf --no-dereference "$package/$entry" "$stateDir/$entry"
                done

                for entry in "$package"/conf/*; do
                  case "$(basename "$entry")" in
                    openfire.xml | security.xml) continue ;;
                  esac
                  ln -sf --no-dereference "$entry" "$stateDir/conf/$(basename "$entry")"
                done

                # The `admin` plugin is a directory of `opt/plugins`,
                # and Openfire reads it in place, unlike the jars.
                ln -sf --no-dereference \
                  "$package/plugins/admin" \
                  "$stateDir/plugins/admin"

                for entry in "$package"/resources/*; do
                  [ "$(basename "$entry")" = "security" ] && continue
                  ln -sf --no-dereference "$entry" "$stateDir/resources/$(basename "$entry")"
                done

                ln -sf --no-dereference \
                  "$package/resources/security/java.security" \
                  "$stateDir/resources/security/java.security"
              ''
              # The state files are real copies, because the server opens them for writing
              # so they can't be symlink into the (read-only) Nix store.
              ''
                for file in \
                  conf/security.xml \
                  resources/security/keystore \
                  resources/security/truststore \
                  resources/security/client.truststore; do
                  [ -e "$stateDir/$file" ] && continue
                  install --mode=600 "$(readlink -f "$package/$file")" "$stateDir/$file"
                done
              ''
              # Install the configuration, once. The directory already names the version
              # (`/var/lib/openfire/<version>`), so no file has to record it.
              ''
                if [ ! -e "$stateConfig" ]; then
                  echo "Installing Openfire into $stateDir"
                  installConfiguration
                fi
              ''
            ]
            # When `forge.apps.openfire.overwriteConfig` is set, Nix's settings prevail.
            ++ [
              ''
                if [ "''${OVERWRITE_CONFIG:-0}" = 1 ]; then
                  installConfiguration
                  echo "Configuring Openfire from $stateConfig"
                fi
              ''
            ]
          );
        };

        secrets.admin-password = {
          value = "admin";
          description = "Password of the Openfire administrator account.";
        };
        secrets.encryption-key = {
          # Openfire encrypts stored passwords with AES,
          # so the key must be 32 bytes long (i.e. 32 characters, not a 64-character hex string).
          value = "insecure-default-encryption-key!";
          description = "Key used to encrypt stored passwords (32 bytes).";
          generator = "${lib.getExe pkgs.openssl} rand -hex 16";
        };

        endpoints = {
          admin = {
            port = app.parameters.adminPort;
          };
          admin-secure = {
            port = app.parameters.adminSecurePort;
            appProtocol = "https";
          };
          client = {
            port = app.parameters.clientPort;
            appProtocol = "xmpp";
          };
        };
      };

      runtimes.nixos = {
        enable = true;

        nixosConfig =
          { config, lib, ... }:
          let
            cfg = config.forge.apps.openfire;
          in
          {
            options.forge.apps.openfire = {
              package = lib.mkOption {
                type = lib.types.package;
                default = server;
                defaultText = lib.literalExpression "the bundle of the recipe";
                description = ''
                  The package of the server, with the plugins it bundles.

                  The tree of the server is the one of the recipe's package,
                  so the package has to be built from the same version of Openfire.

                  Using the administration console to install or replace plugins is not supported.
                '';
                example = lib.literalExpression ''
                  pkgs.openfire.override {
                    plugins = with pkgs.openfire.availablePlugins; [ rest-api galene ];
                  }
                '';
              };

              settings = lib.mkOption {
                type = (pkgs.formats.xml { withHeader = false; }).type;
                default = { };
                description = ''
                  The `openfire.xml` configuration.
                '';
              };

              overwriteConfig = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = ''
                  Whether to install the configuration into the state directory on every start,
                  discarding any change made in the administration console.
                '';
              };

              autoUpdateState = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = ''
                  Whether to copy the state of the previous version
                  into the state directory of this one when it starts for the first time.

                  The previous state directory is never modified,
                  so a rollback is a matter of deploying the previous version again.

                  See also the [upgrade guide](https://download.igniterealtime.org/openfire/docs/latest/documentation/upgrade-guide.html).
                '';
              };
            };

            config = {
              # The tree of the server is linked from the package of the recipe,
              # and so is the name of the state directory;
              # only the plugin jars are read from `package`. The component that does that is
              # built when the package is evaluated, before the module exists, so it cannot
              # follow the option: a bundle of another version would mix its jars with the
              # tree and the state directory of this one, and be refused here instead.
              assertions = [
                {
                  assertion = (cfg.package.version or null) == server.version;
                  message = ''
                    `forge.apps.openfire.package` must bundle Openfire ${server.version},
                    the version of the application, because the tree of the server and the
                    state directory come from the package of the recipe.
                    The package has version ${toString (cfg.package.version or "none")}.
                  '';
                }
              ];

              # The defaults of the configuration are written here, next to the elements
              # they default, so that a deployment overrides them in the same option.
              # The ports are the only parameters, because the recipe builds the `endpoints`
              # of the component from them; nothing else of the configuration is read
              # before the module renders it into `openfire.xml`.
              forge.apps.openfire.settings = {
                autosetup = {
                  run = lib.mkDefault "true";
                  locale = lib.mkDefault "en";
                  xmpp = {
                    domain = lib.mkDefault "localhost";
                    fqdn = lib.mkDefault "localhost";
                    auth.anonymous = lib.mkDefault "true";
                    socket.ssl.active = lib.mkDefault "true";
                  };
                  encryption = {
                    algorithm = lib.mkDefault "AES";
                    key = lib.mkDefault "__encryption-key__";
                  };
                  database.mode = lib.mkDefault "embedded";
                  admin = {
                    email = lib.mkDefault "admin@example.com";
                    password = lib.mkDefault "__admin-password__";
                  };
                  authprovider.mode = lib.mkDefault "default";
                };
                adminConsole = {
                  port = lib.mkDefault (toString app.parameters.adminPort);
                  securePort = lib.mkDefault (toString app.parameters.adminSecurePort);
                  interface = lib.mkDefault "0.0.0.0";
                };
                # The setup needs the locale inside `autosetup`,
                # and the server keeps it as a top-level property, which it reads at every start;
                # they are two properties of the XML, so each one is defaulted here.
                locale = lib.mkDefault "en";
                connectionProvider.className = lib.mkDefault "org.jivesoftware.database.EmbeddedConnectionProvider";
              };

              systemd.services.openfire = {
                serviceConfig = {
                  # Same as upstream's service, because Openfire keeps a socket per client session,
                  # so the default limit of 1024 open files is reached by a modest number of connections.
                  LimitNOFILE = 50000;
                  # The state directory holds the database and the keystores,
                  # so it must not be readable by other users.
                  StateDirectoryMode = "0700";
                  # Same as upstream's service, because on SIGTERM Openfire exits with 143,
                  # which systemd would report as a failure and retry.
                  SuccessExitStatus = 143;
                };
                # `openfire.xml` is generated once, in the store, with the placeholders of
                # the secrets in it; they are replaced when the service starts.
                environment.OPENFIRE_DOCUMENT = (pkgs.formats.xml { }).generate "openfire.xml" {
                  jive = cfg.settings;
                };
                environment = {
                  # Whether the configuration is installed on every start,
                  # or only when the state directory is created;
                  # passed through the environment because the recipe cannot read the options of the module.
                  OVERWRITE_CONFIG = lib.optionalString cfg.overwriteConfig "1";
                };
                preStart = ''
                  stateDir=${component.process.stateDir}
                  stateRoot=$(dirname "$stateDir")
                ''
                # On the first start of this version the state of the previous one,
                # if there is any, is the newest sibling directory.
                # The directory is set up once its `conf` exists,
                # which both the copy below and the component create.
                + ''
                  previous=
                  if [ ! -e "$stateDir/conf" ]; then
                    previous="$(ls -d "$stateRoot"/*/ 2>/dev/null || true)"
                    previous="$(printf '%s\n' "$previous" | grep --invert-match --fixed-strings "$stateDir/" || true)"
                    previous="$(printf '%s\n' "$previous" | sort --version-sort | tail --lines=1)"
                  fi
                  if [ -n "$previous" ]; then
                    ${
                      if cfg.autoUpdateState then
                        ''
                          echo "Copying the state of $(basename "$previous") into $stateDir"
                          mkdir --parents "$stateDir/conf" "$stateDir/resources"

                          [ -e "$previous/conf" ] && cp --archive "$previous/conf/." "$stateDir/conf/"
                          [ -e "$previous/resources/security" ] &&
                            cp --archive "$previous/resources/security" "$stateDir/resources/"
                          [ -e "$previous/embedded-db" ] && cp --archive "$previous/embedded-db" "$stateDir/"
                        ''
                      else
                        ''
                            echo >&2 "warning: $stateDir starts with an empty state, while $(basename "$previous") has one"
                            echo >&2 "warning: enable \`forge.apps.openfire.autoUpdateState\` to copy it over,"
                            echo >&2 "warning: or migrate it by hand, see the upgrade guide."
                          fi
                        ''
                    }
                  fi

                  rm -rf "$stateDir"/plugins
                  mkdir -p "$stateDir/plugins"
                ''
                # The plugins are the jars the package bundles:
                # the wrapper merges the plugins of the server itself (`search`)
                # and those it selects into `opt/plugins`.
                # The directory that holds them is real and only the jars are linked,
                # because Openfire extracts each jar into `plugins/<name>/` when it starts.
                + ''
                  for jar in ${cfg.package}/opt/plugins/*.jar; do
                    ln -sf --no-dereference "$jar" "$stateDir/plugins/$(basename "$jar")"
                  done
                '';
              };

            };
          };
      };
    };

    test.services = {
      packages = [ pkgs.curl ];

      nixosConfig = {
        forge.apps.openfire = {
          # The plugins are the jars the package bundles, so the test asks for a bundle
          # that has the REST API and the Galene plugin in it.
          package = pkgs.openfire.override {
            plugins = with pkgs.openfire.availablePlugins; [
              rest-api
              galene
            ];
          };
          settings = {
            # The REST API plugin only serves its endpoints when its own switch is on.
            plugin.restapi.enabled = "true";
            # And the console answers them only when it honours the wildcard exclusion
            # that the plugin registers.
            adminConsole.access."allow-wildcards-in-excludes" = "true";
            # The settings take priority over the parameters: the console listens on 9092 for TLS,
            # while `adminSecurePort` still says 9091.
            adminConsole.securePort = "9092";
          };
          # The test checks the migration of the state directory from another version.
          autoUpdateState = true;
        };
      };

      script = lib.concatStringsSep "\n" [
        # Endpoints of the checks and the helpers used by them.
        ''
          set +o pipefail

          baseUrl="http://127.0.0.1:${toString app.parameters.adminPort}"
          credentials="admin:${component.secrets.admin-password.value}"

          curl_api() {
            curl --silent --fail --user "$credentials" --header "Accept: application/json" "$@"
          }

          waitForJournal() {
            for _ in $(seq 1 150); do
              journalctl --unit openfire.service | grep -q "$1" && return 0
              sleep 2
            done
            return 1
          }
        ''

        # Wait for the plugins:
        # the administration console starts serving before plugin initialisation completes,
        # and the REST API is only usable once its plugin registered its authentication bypass.
        # It's enough to wait for the console to redirect to its login page
        # rather than to the setup wizard.
        ''
          if ! waitForJournal "Finished processing all plugins"; then
            echo "the plugins of Openfire were not processed"
            exit 1
          fi

          curl --silent --fail --retry 60 --retry-delay 2 --retry-all-errors \
            --output /dev/null "$baseUrl/login.jsp"
          redirect="$(curl --silent --output /dev/null --write-out '%{http_code} %{redirect_url}' "$baseUrl/index.jsp")"
          case "$redirect" in
            "302 "*"login.jsp"*)
              ;;
            *)
              echo "unexpected response of the administration console: $redirect"
              exit 1
              ;;
          esac
        ''

        # Check that the plugins selected by the configuration are loaded.
        ''
          for plugin in galene restapi; do
            if ! journalctl --unit openfire.service | grep -q "Successfully loaded plugin '$plugin-"; then
              echo "the $plugin plugin is not loaded"
              exit 1
            fi
          done
        ''

        # Check that the secure administration console serves its login page over TLS.
        # Openfire generates a self-signed certificate during the setup, hence `--insecure`.
        # The port is the one of the settings, which takes priority over `adminSecurePort`.
        ''
          if ! curl --silent --fail --insecure --output /dev/null \
            "https://127.0.0.1:9092/login.jsp"; then
            echo "the secure administration console does not serve its login page"
            exit 1
          fi
        ''

        # Check that users can be managed through the REST API.
        ''
          if ! curl_api "$baseUrl/plugins/restapi/v1/users" | grep -q '"username":"admin"'; then
            echo "the REST API does not list the administrator account"
            exit 1
          fi

          if ! curl --silent --fail --user "$credentials" --header "Content-Type: application/json" \
            --data '{"username":"alice","password":"alice"}' \
            "$baseUrl/plugins/restapi/v1/users"; then
            echo "the REST API cannot create a user"
            exit 1
          fi
          if ! curl_api "$baseUrl/plugins/restapi/v1/users/alice" | grep -q '"username":"alice"'; then
            echo "the REST API does not return the created user"
            exit 1
          fi
        ''

        # Check that chat rooms can be created through the REST API.
        # The room is fetched by name rather than listed,
        # because the list defaults to the rooms that are listed in the directory (`type=public`),
        # which a room created with these fields is not.
        ''
          if ! curl --silent --fail --user "$credentials" --header "Content-Type: application/json" \
            --data '{"roomName":"forge","naturalName":"Forge","description":"Created by the test"}' \
            "$baseUrl/plugins/restapi/v1/chatrooms"; then
            echo "the REST API cannot create a chat room"
            exit 1
          fi

          room="$(curl --silent --user "$credentials" --header "Accept: application/json" \
            "$baseUrl/plugins/restapi/v1/chatrooms/forge" || true)"
          if ! printf '%s' "$room" | grep -q '"roomName":"forge"'; then
            echo "unexpected chat room: $room"
            exit 1
          fi
        ''

        # The configuration of the server is generated from the settings: the console
        # element and the plugin switch are what the deployment declares on top of the
        # defaults, and the console port of the settings took priority over the
        # parameter. The elements that Openfire rewrites on start are checked by asking
        # the server, above.
        ''
          configuration=${component.process.stateDir}/conf/openfire.xml
          if ! grep -q "EmbeddedConnectionProvider" "$configuration"; then
            echo "the configuration of the server is not the generated one"
            exit 1
          fi
          if ! grep -q "<securePort>9092</securePort>" "$configuration"; then
            echo "the console port of the settings did not take priority over the parameter"
            exit 1
          fi
          if ! grep -q "<restapi>" "$configuration"; then
            echo "the settings of the plugins are not in the configuration"
            exit 1
          fi
        ''

        # Check that the XMPP service answers a stream header,
        # and names the configured domain in it.
        ''
          if ! timeout 10 bash -c "exec 3<>/dev/tcp/127.0.0.1/${toString app.parameters.clientPort}"; then
            echo "the XMPP client-to-server port does not accept connections"
            exit 1
          fi

          response="$(
            exec 3<>/dev/tcp/127.0.0.1/${toString app.parameters.clientPort} || exit 1
            printf '%s' "<?xml version='1.0'?><stream:stream to='localhost' xmlns='jabber:client' xmlns:stream='http://etherx.jabber.org/streams' version='1.0'>" >&3
            timeout 10 dd bs=1 count=256 2>/dev/null <&3 || true
          )"

          case "$response" in
            *"from='localhost'"* | *"from=\"localhost\""*)
              ;;
            *)
              echo "unexpected XMPP stream header: $response"
              exit 1
              ;;
          esac
        ''

        # Check the migration to the state directory of another version. The
        # directory of this version is set aside and a directory of an older version
        # is put in its place, which is what a version change looks like to the
        # module: it copies the state of the older one into the directory of the new
        # one before the server starts.
        ''
          stateDir=${component.process.stateDir}
          stateRoot=$(dirname "$stateDir")

          mv "$stateDir" "$stateRoot/5.0.0"

          systemctl restart openfire.service

          if [ ! -e "$stateDir/embedded-db" ]; then
            echo "the state of the previous version was not copied into the new state directory"
            exit 1
          fi
          if [ ! -e "$stateRoot/5.0.0/embedded-db" ]; then
            echo "the state directory of the previous version was modified"
            exit 1
          fi
          # The locale is installed with the configuration, so a restart keeps it;
          # without it, the server would fall back to the locale of its environment.
          if ! grep -q "<locale>en</locale>" "$stateDir/conf/openfire.xml"; then
            echo "the locale did not survive the restart"
            exit 1
          fi

          # The migrated server answers with the data that came from the previous
          # version. The plugins of the restarted server take a moment to load, so
          # the API is polled rather than queried once.
          for _ in $(seq 1 60); do
            if curl_api "$baseUrl/plugins/restapi/v1/users/alice" | grep -q '"username":"alice"'; then
              break
            fi
            sleep 2
          done
          curl_api "$baseUrl/plugins/restapi/v1/users/alice" | grep -q '"username":"alice"'
        ''
      ];
    };
  };
}
