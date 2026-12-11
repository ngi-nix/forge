{
  lib,
  maven,
  fetchFromGitHub,
  jdk_headless,
  makeWrapper,
  coreutils,
}:
maven.buildMavenPackage rec {
  pname = "openfire-unwrapped";
  version = "5.1.2";

  src = fetchFromGitHub {
    owner = "igniterealtime";
    repo = "Openfire";
    tag = "v${version}";
    hash = "sha256-QeTEYF0PEoE7Er18/oHGLUDoMGxRT3EnQip+8iRtkAQ=";
  };

  mvnJdk = jdk_headless;
  mvnHash = "sha256-7eOzOFoTdQdu1VvswfBW5fFLPYbTQsxijIKLAAev4ag=";

  # Some deps require internet for tests.
  mvnParameters = "-Dmaven.test.skip";

  nativeBuildInputs = [ makeWrapper ];

  preBuild = ''
    substituteInPlace distribution/src/bin/openfirectl \
      --replace-fail '"$(id -u)"' '"$(${lib.getExe' coreutils "id"} -u)"'
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/{bin,opt}

    cp -R ./distribution/target/distribution-base/* $out/opt
    ln -s $out/opt/lib $out/lib

    for file in openfire.sh openfirectl; do
      wrapProgram $out/opt/bin/$file \
        --set JAVA_HOME ${jdk_headless.home}
      install -Dm555 $out/opt/bin/$file -t $out/bin
    done

    runHook postInstall
  '';

  meta = {
    description = "An XMPP server.";
    homepage = "https://github.com/igniterealtime/Openfire";
    changelog = "https://github.com/igniterealtime/Openfire/releases/tag/v${version}";
    license = lib.licenses.asl20;
    platforms = lib.platforms.all;
    teams = with lib.teams; [ ngi ];
    mainProgram = "openfire.sh";
  };
}
