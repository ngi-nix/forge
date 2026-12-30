{
  lib,
  stdenv,
  fetchFromGitHub,
  copyPkgconfigItems,
  makePkgconfigItem,
  validatePkgConfig,
  cmocka,
  testers,
  gitUpdater,
}:

let
  inherit (stdenv.hostPlatform) isStatic extensions;
  libName = "libiso14229${if isStatic then ".a" else extensions.sharedLibrary}";
  cflags = [
    "-O2"
    "-Wall"
    "-Wextra"
    "-DUDS_TP_ISOTP_SOCK"
    "-DUDS_TP_ISOTP_C_SOCKETCAN"
    "-DUDS_LOG_LEVEL=UDS_LOG_INFO"
  ];
in
stdenv.mkDerivation (finalAttrs: {
  pname = "iso14229";
  version = "0.11.0";

  src = fetchFromGitHub {
    owner = "driftregion";
    repo = "iso14229";
    tag = finalAttrs.version;
    hash = "sha256-16fZB1kI2iuct1pZgKGrmlln7u3Ax04lvC4I1NMxhms=";
  };

  strictDeps = true;

  nativeBuildInputs = [
    copyPkgconfigItems
    validatePkgConfig
  ];

  pkgconfigItems = [
    (makePkgconfigItem rec {
      name = "iso14229";
      inherit (finalAttrs) version;
      inherit (finalAttrs.meta) description;
      cflags = [
        "-I${variables.includedir}"
        "-DUDS_TP_ISOTP_SOCK"
        "-DUDS_TP_ISOTP_C_SOCKETCAN"
      ];
      libs = [
        "-L${variables.libdir}"
        "-liso14229"
      ];
      variables = rec {
        prefix = "${placeholder "out"}";
        includedir = "${prefix}/include";
        libdir = "${prefix}/lib";
      };
    })
  ];

  buildPhase = ''
    runHook preBuild

    $CC ${lib.escapeShellArgs cflags} ${
      lib.optionalString (!isStatic) "-fPIC"
    } -c iso14229.c -o iso14229.o
    ${
      if isStatic then
        "$AR rcs ${libName} iso14229.o"
      else
        "$CC -shared -Wl,-soname,${libName} -o ${libName} iso14229.o"
    }

    runHook postBuild
  '';

  doCheck = true;

  checkInputs = [
    cmocka
  ];

  checkPhase = ''
    runHook preCheck

    ln -sf ../iso14229.h src/iso14229.h
    ln -sf ../iso14229.c src/iso14229.c

    $CC -I. -DUDS_TP_ISOTP_MOCK -DUDS_CUSTOM_MILLIS -DUDS_LOG_LEVEL=UDS_LOG_VERBOSE \
      iso14229.c test/env.c test/test_server.c -lcmocka -o test_server
    ./test_server

    $CC -I. -DUDS_TP_ISOTP_MOCK -DUDS_CUSTOM_MILLIS -DUDS_LOG_LEVEL=UDS_LOG_VERBOSE -DUDS_LINES \
      iso14229.c test/env.c test/test_client.c -lcmocka -o test_client
    ./test_client

    $CC -I. -DUDS_CUSTOM_MILLIS -DUDS_LINES -DUDS_LOG_LEVEL=UDS_LOG_VERBOSE \
      -DUDS_TP_ISOTP_MOCK -DUDS_TP_ISOTP_SOCK -DUDS_TP_ISOTP_C_SOCKETCAN \
      iso14229.c test/env.c test/test_tp_isotp_compliance.c -lcmocka -o test_tp_isotp_compliance
    ./test_tp_isotp_compliance mock

    $CC -c iso14229.c -o test_prefix.o
    bash test/test_prefix.sh test_prefix.o

    $CC -I. -Wl,--gc-sections iso14229.c test/test_log_disable.c -o test_log_disable_c
    bash test/test_log_disable.sh test_log_disable_c

    $CC -I. -DUDS_TP_ISOTP_SOCK -DUDS_TP_ISOTP_C_SOCKETCAN -DUDS_LOG_LEVEL=UDS_LOG_INFO \
      examples/linux_rdbi_wdbi/server.c -L. -liso14229 -o test_link_example

    bash test/test_version.sh

    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall

    install -Dm644 iso14229.h -t $out/include
    install -Dm644 iso14229.c -t $out/share/iso14229
    install -Dm${if isStatic then "644" else "755"} ${libName} -t $out/lib

    runHook postInstall
  '';

  passthru = {
    tests.pkg-config = testers.testMetaPkgConfig finalAttrs.finalPackage;
    updateScript = gitUpdater {
      ignoredVersions = "(^v|\\+)";
    };
  };

  meta = {
    description = "ISO 14229 (UDS - Unified Diagnostic Services) server and client C library";
    homepage = "https://github.com/driftregion/iso14229";
    changelog = "https://github.com/driftregion/iso14229/releases/tag/${finalAttrs.version}";
    license = lib.licenses.mit;
    pkgConfigModules = [ "iso14229" ];
    platforms = lib.platforms.linux;
    teams = with lib.teams; [ ngi ];
  };
})
