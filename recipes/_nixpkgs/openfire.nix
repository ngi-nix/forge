{
  lib,
  symlinkJoin,
  callPackage,
  openfire-unwrapped,
  runCommandLocal,
  unzip,
  gnused,
  availablePlugins ? callPackage ./openfire-plugins.nix { },
  # Any package that installs `$out/opt/plugins/${plugin}.jar` can be used here,
  # and none is bundled by default: the plugins a server serves are a choice of the
  # deployment, which selects them with `plugins = [ pkgs.openfire.availablePlugins.galene ];`
  plugins ? [ ],
}:
let
  # Each plugin declares the Openfire version it needs.
  # That compatibility is a property of the bundle rather than of a single package,
  # so it is checked here, against the server that is actually merged,
  # instead of in a running server.
  minServerVersionTest =
    runCommandLocal "openfire-min-server-version-test"
      {
        nativeBuildInputs = [
          unzip
          gnused
        ];
      }
      ''
        failed=

        for plugin in ${lib.concatStringsSep " " plugins}; do
          for jar in "$plugin"/opt/plugins/*.jar; do
            minimum="$(unzip -p "$jar" plugin.xml | sed -n 's|.*<minServerVersion>\(.*\)</minServerVersion>.*|\1|p' | head --lines=1)"
            if [ -z "$minimum" ]; then
              continue
            fi

            newest="$(printf '%s\n%s\n' "$minimum" "${openfire-unwrapped.version}" | sort --version-sort | tail --lines=1)"
            if [ "$newest" != "${openfire-unwrapped.version}" ]; then
              echo "$(basename "$jar") needs Openfire $minimum, but this bundle has ${openfire-unwrapped.version}" >&2
              failed=1
            fi
          done
        done

        if [ -n "$failed" ]; then
          exit 1
        fi

        touch $out
      '';
in
symlinkJoin {
  pname = "openfire";
  inherit (openfire-unwrapped) version;
  paths = [ openfire-unwrapped ] ++ plugins;

  passthru = {
    inherit availablePlugins plugins;
    tests.min-server-version = minServerVersionTest;
  };

  meta = openfire-unwrapped.meta // {
    description =
      if plugins == [ ] then
        openfire-unwrapped.meta.description
      else
        "An XMPP server bundled with ${
          lib.concatMapStringsSep " and " (plugin: lib.removePrefix "openfire-" plugin.pname) plugins
        }";
  };
}
