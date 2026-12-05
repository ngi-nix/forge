{
  forge-lib,
  lib,
  config,
  pkgs,
  ...
}:
let
  app = config.apps.alps;
  configFile = app.services.components.alps.process.configData."config.toml".source;
in
{
  pkgs.alps = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.alps;
    };
  };
  apps.alps = {
    displayName = "Alps";
    description = "Simple, extensible webmail client.";
    categories = with forge-lib.categories; [ Email ];
    usage = ''
      Alps is a simple and extensible webmail client. It connects to an existing
      IMAP server for reading mail and an SMTP server for sending mail.

      Update `provider.imap.server` and `smtp.server` in the recipe to point to
      a real IMAP/SMTP server before using it.

      Webmail interface: [http://localhost:${toString app.services.components.alps.endpoints.web.forwardedPort}](http://localhost:${toString app.services.components.alps.endpoints.web.forwardedPort})
    '';

    ngi.grants = {
      Commons = [ "Alps" ];
    };

    links = {
      website = "https://git.sr.ht/~migadu/alps";
      source = "https://git.sr.ht/~migadu/alps";
      docs = "https://git.sr.ht/~migadu/alps/tree/main/item/docs/CONFIGURATION.md";
    };

    parameters = {
      port = {
        value = 1323;
        description = "Port of the Alps webmail interface.";
      };
    };

    services = {
      components.alps = {
        process = {
          configModule = {
            inputs = import ./_upstream/config-files.nix;
            modules = [
              {
                settings = {
                  server.addr = ":${toString app.parameters.port}";
                  provider.imap.server = "imaps://mail.example.com:993";
                  smtp.server = "smtps://mail.example.com:465";
                };
              }
            ];
            settings."config.toml" = [ "settings" ];
          };
          references.configFile = "https://git.sr.ht/~migadu/alps/tree/main/item/docs/CONFIGURATION.md";
          command = pkgs.alps;
          # Run `usage-spec flag alps alps cmd/alps/main.go 'flag.Parse()' flag.CommandLine ''` in this directory after an update of the
          # package. The command writes the usage spec of the package.
          usageSpec = lib.importJSON ./alps.usage.json;
          argv = [
            "--config"
            "$XDG_CONFIG_HOME/config.toml"
          ];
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
      curl="curl --retry 10 --retry-max-time 120 --retry-all-errors"
      $curl -fs localhost:${toString app.parameters.port}/ | grep -i "alps"
    '';

    test.services.containerScript = ''
      # A file at `/config/config.toml` replaces the file of the image. The
      # default arguments expand `$XDG_CONFIG_HOME`.
      config=$(mktemp --directory)
      podman run --rm --network none --entrypoint cat localhost/alps:latest ${configFile} |
        sed 's/":${toString app.parameters.port}"/":1324"/' > "$config/config.toml"
      chmod a+r "$config/config.toml"
      podman run --detach --name configured --publish 1324:1324 \
        --volume "$config/config.toml:/config/config.toml:ro" localhost/alps:latest
      curl --retry 10 --retry-max-time 120 --retry-all-errors -fs localhost:1324/ | grep -i "alps"
      podman logs configured 2>&1 | grep --fixed-strings "Config: config.toml -> /config/config.toml"
      podman rm --force configured
    '';
  };
}
