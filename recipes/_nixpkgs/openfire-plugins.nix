# Plugins for the Openfire XMPP server.
#
# Openfire's own tree does not contain the plugins:
# each  is a separate Maven project whose parent POM is in
# `https://igniterealtime.org/archiva/repository/maven/`,
# and whose `openfire-plugin-assembly` output is the jar that Openfire loads.
#
# Each package builds its jar from the tagged source
# and installs it into `$out/opt/plugins`,
# which is the layout that the `openfire` wrapper merges
# and that the server reads from its state directory.
{
  lib,
  maven,
  fetchFromGitHub,
  jdk_headless,
  runCommandLocal,
  unzip,
  gnused,
}:
let
  buildOpenfirePlugin =
    {
      pname,
      owner,
      repo,
      version,
      srcHash,
      mvnHash,
      # Name of the jar inside the plugin assembly, as expected by Openfire.
      jarName,
      meta ? { },
    }:
    maven.buildMavenPackage (finalAttrs: {
      pname = "openfire-${pname}";
      inherit version;

      src = fetchFromGitHub {
        inherit owner repo;
        tag = "v${version}";
        hash = srcHash;
      };

      mvnJdk = jdk_headless;
      inherit mvnHash;

      # The tests of these plugins need a running Openfire server.
      mvnParameters = "-Dmaven.test.skip";

      installPhase = ''
        runHook preInstall

        install -Dm644 target/*openfire-plugin-assembly.jar $out/opt/plugins/${jarName}.jar

        runHook postInstall
      '';

      # The descriptor inside the jar is the only part of the plugin
      # that is produced by upstream's own build,
      # so it is what pins the artifact to the source:
      # a tag that does not match the version it advertises,
      # or an assembly that is not the plugin, is caught without a running server.
      passthru.tests.descriptor =
        runCommandLocal "openfire-${pname}-descriptor-test"
          {
            nativeBuildInputs = [
              unzip
              gnused
            ];
          }
          ''
            if ! descriptor="$(unzip -p ${finalAttrs.finalPackage}/opt/plugins/${jarName}.jar plugin.xml)"; then
              echo "the jar has no plugin.xml descriptor"
              exit 1
            fi

            declared="$(printf '%s' "$descriptor" | sed -n 's|.*<version>\(.*\)</version>.*|\1|p' | head --lines=1)"
            if [ "$declared" != "${version}" ]; then
              echo "the descriptor declares version '$declared' instead of '${version}'"
              exit 1
            fi

            touch $out
          '';

      meta = {
        platforms = lib.platforms.all;
        sourceProvenance = with lib.sourceTypes; [ fromSource ];
        teams = with lib.teams; [ ngi ];
      }
      // meta;
    });
in
{
  rest-api = buildOpenfirePlugin {
    pname = "rest-api";
    owner = "igniterealtime";
    repo = "openfire-restAPI-plugin";
    version = "1.12.0";
    srcHash = "sha256-XA9vBjETcTPgGotZak2v16MsXsZcBZVG6ysFttYq5EU=";
    mvnHash = "sha256-vz0fpsBkuuML3WKhIEv2rzpkfVyEOVFPnV43da2EBD0=";
    jarName = "restAPI";

    meta = {
      description = "Administration of an Openfire server through a REST API.";
      homepage = "https://github.com/igniterealtime/openfire-restAPI-plugin";
      license = lib.licenses.asl20;
    };
  };

  galene = buildOpenfirePlugin {
    pname = "galene";
    owner = "igniterealtime";
    repo = "openfire-galene-plugin";
    version = "0.9.7";
    srcHash = "sha256-ECuA+MwUmizBl0aMAw/8KVMtinHK4lpBx11DBP1zp9o=";
    mvnHash = "sha256-HVv1mxr3o1whcLVG8eNNSvrhyzFPQDyDhuDPDgbRShQ=";
    jarName = "galene";

    meta = {
      description = "Galene video conferencing integration for an Openfire server.";
      homepage = "https://github.com/igniterealtime/openfire-galene-plugin";
      license = lib.licenses.asl20;
    };
  };
}
