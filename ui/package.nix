{
  lib,
  buildElmApplication,
  fetchzip,
  jq,
  symlinkJoin,
  esbuild,
  nodejs,

  appIcons,
  appScreenshots,

  _forge,
  highlight-js,
  nix-module-form,

  roboto-flex,
  fira-code,
  runCommand,
  ...
}:

let
  main = buildElmApplication {
    pname = "forge-ui-elm";
    version = "0.1.0";
    src = ./.;
    elmLock = ./elm.lock;
    entry = [ "src/Main.elm" ];
    output = "js/Elm.js";
    doMinification = true;
    useTerser = true;
    enableOptimizations = true;
  };

  validateConfig = buildElmApplication {
    pname = "forge-ui-validate-config";
    version = "0.1.0";
    src = ./.;
    elmLock = ./elm.lock;
    entry = [ "src/ValidateConfig.elm" ];
    output = "validate-config.js";
  };

  fonts = runCommand "forge-fonts" { } ''
    mkdir -p $out
    cp ${roboto-flex}/share/fonts/truetype/*.ttf $out/RobotoFlex.ttf
    cp ${fira-code}/share/fonts/truetype/*.ttf $out/FiraCode-VF.ttf
  '';

  defaultIcon = ./src/app-icon.svg;

  bootstrapCss = fetchzip rec {
    pname = "bootstrap";
    # TODO updateScript
    version = "5.3.8";
    url = "https://github.com/twbs/bootstrap/releases/download/v${version}/bootstrap-${version}-dist.zip";
    hash = "sha256-StRhHJIRGzguLlo0BGOAMy0PCCmMovzgU/5xZJgVrqQ=";
  };
in
symlinkJoin {
  name = "forge-ui";
  paths = [ main ];
  postBuild = ''
    pushd $out

    # Copy static files
    cp ${./src/index.html} index.html
    cp ${./src/404.html} 404.html
    cp ${./src/assets/favicon.svg} favicon.svg

    mkdir -p css js/src fonts assets

    cp -aR ${./src/css}/. css
    cp -aR ${./src/js}/. js/src
    cp -aR ${./src/assets}/. assets/
    cp -aR ${fonts}/. fonts/

    chmod -R u+w css js fonts assets

    install -D ${bootstrapCss}/css/bootstrap.min.css bootstrap/css/bootstrap.min.css
    install -D ${highlight-js}/theme.css css/highlightjs-theme.css

    install -D ${highlight-js}/highlight.min.js js/highlight.min.js
    install -D ${nix-module-form}/forms-island.js js/forms-island.js
    install -D ${nix-module-form}/forms-island.css css/forms-island.css

    # Rename minimized Elm output
    mv js/Elm.min.js js/Elm.js

    ${esbuild}/bin/esbuild --bundle --outfile=js/main.js --minify js/src/main.js
    rm -rf js/src

    # Symlink config files
    ln -s ${_forge.config} forge-config.json
    ln -s ${_forge.options} forge-options.json

    # validate generated json against the Elm ui decoder to prevent production breaking runtime errors
    ${lib.getExe nodejs} ${./tests/validate-config.js} ${validateConfig}/validate-config.js forge-config.json forge-options.json

    # Create resources directory and copy default icon
    mkdir -p resources/apps
    cp ${defaultIcon} resources/apps/app-icon.svg

    # Process each app: copy icons and create HTML routes
    for app in $(${lib.getExe jq} '.apps.[].name' -r forge-config.json); do
      # Copy custom icon if it exists, otherwise use default
      mkdir -p "resources/apps/$app"
      if [ -f "${appIcons}/$app/icon.svg" ]; then
        cp "${appIcons}/$app/icon.svg" "resources/apps/$app/icon.svg"
      fi

      # Copy screenshots if they exist
      if [ -d "${appScreenshots}/$app" ]; then
        cp -rL "${appScreenshots}/$app" "resources/apps/$app/screenshots"
      fi

      # Create SPA routing for this app (github pages workaround)
      mkdir -p "app/$app"
      ln -s $out/index.html "app/$app/index.html"

      # For backward compatibility with the -app namespace
      mkdir -p "app/$app-app"
      ln -s $out/index.html "app/$app-app/index.html"
    done

    for page in apps pkgs recipe recipe/options; do
      mkdir -p "$page"
      ln -s $out/index.html "$page/index.html"
    done

    # Install docs
    ln -s ${_forge.docs} docs

    popd
  '';
  passthru = { inherit bootstrapCss fonts nix-module-form; };
}
