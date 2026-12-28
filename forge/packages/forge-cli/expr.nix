# Evaluated by `forge`, with the arguments from its command line.
# The arguments are passed only when an attribute is selected, hence `result`.
{
  # Application name.
  app,
  # Attribute path of the application output, for example `container`.
  output,
  # JSON object of the parameters, with string values.
  parameters,
  # Whether to use the flake outputs with unfree packages allowed.
  allowUnfree,
}:
let
  flakeSrc = "@flakeSrc@";
  flakeNarHash = "@flakeNarHash@";

  forgeSrc = "@forgeSrc@";
  forgeNarHash = "@forgeNarHash@";

  # Locked flakes, so that they can be used in pure evaluation:
  # the flake with the applications, and `forge` for its library.
  flake = builtins.getFlake "path:${flakeSrc}?narHash=${flakeNarHash}";
  forge = builtins.getFlake "path:${forgeSrc}?narHash=${forgeNarHash}";
  inherit (forge.inputs.nixpkgs) lib;

  # Flake outputs, or the outputs with unfree packages allowed
  # (`legacyPackages.unfree`, see `flakeModules.base`).
  packages =
    if allowUnfree then
      flake.legacyPackages."@system@".unfree
        or (throw "The flake has no outputs with unfree packages allowed (`legacyPackages.unfree`).")
    else
      flake.packages."@system@";

  availableApp = packages.apps.${app} or (throw "Application `${app}` is not available.");

  # An unfree app which is not allowed is replaced by an unfree warning,
  # without `override`.
  forgeApp =
    if lib.isFunction (availableApp.override or null) then
      availableApp
    else
      throw "Application `${app}` is unfree or depends on an unfree package. Use `--allow-unfree` to allow it.";

  overriddenApp = forgeApp.override (
    forge.lib.parametersFromStrings {
      appName = app;
      declaredParameters = forgeApp.config.parameters;
      parameterStrings = lib.fromJSON parameters;
    }
  );
in
{
  result =
    if output == "" then
      overriddenApp
    else
      lib.attrByPath (lib.splitString "." output)
        (throw "The application `${app}` has no output `${output}`.")
        overriddenApp;
}
