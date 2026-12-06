{
  writeShellApplication,
  _forge,
  highlight-js,
}:
(writeShellApplication {
  name = "forge-ui-dev";
  text = ''
    out=./ui/build
    mkdir -p $out/js $out/css
    ln -snvf ${_forge.ui.passthru.bootstrapCss} $out/bootstrap
    ln -snvf ${_forge.ui.passthru.fonts} $out/fonts
    ln -snvf ../src/assets/favicon-dev.svg $out/favicon.svg  # use custom icon for dev
    ln -snvf ${_forge.options} $out/forge-options.json
    ln -snvf ${_forge.docs} $out/docs
    ln -snvf ${highlight-js}/highlight.min.js $out/js/highlight.min.js
    ln -snvf ${highlight-js}/theme.css $out/css/highlightjs-theme.css
    ln -snvf ${_forge.ui.passthru.nix-module-form}/forms-island.js $out/js/forms-island.js
    ln -snvf ${_forge.ui.passthru.nix-module-form}/forms-island.css $out/css/forms-island.css
  '';
  passthru = {
    inherit highlight-js;
  };
})
