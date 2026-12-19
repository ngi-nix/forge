# Forge configuration for UI (`forge-config.json`).
#
# Only fields listed here are exported. To show a new field in UI, add it here
# and to Elm decoders (`ui/src/Main/Config.elm`, `ui/src/Main/Config/*.elm`).
# UI package build fails if decoders don't match this file.
{ lib, scrubNixContext }:
let
  pick = lib.getAttrs;

  # Settings which a deployment can change, as NixOS runtime declares them.
  deploySettings =
    app: import ../modules/apps/app/services/runtimes/lib/deploy-settings.nix { inherit lib app; };

  endpoint =
    e:
    pick [ "port" "forwardedPort" "protocol" "appProtocol" ] e
    // {
      proxy = pick [ "path" ] e.proxy;
    };

  endpoints = lib.mapAttrs (_: endpoint);

  # Maintainers from Nixpkgs have more fields (eg. `githubId`, `keys`).
  maintainers = map (
    lib.filterAttrs (
      name: _:
      lib.elem name [
        "name"
        "github"
        "email"
      ]
    )
  );

  app =
    a:
    pick [
      "name"
      "outputName"
      "displayName"
      "description"
      "longDescription"
      "usage"
      "recipePath"
      "categories"
      "broken"
      "unfree"
      # Also read by `forge-ui` development command, to copy the icon.
      "icon"
      "parameters"
      "parameterDescriptions"
    ] a
    // {
      maintainers = maintainers a.maintainers;
      screenshots = map (pick [ "caption" ]) a.screenshots;
      links = pick [ "docs" "source" "website" ] a.links;
      ngi = pick [ "grants" ] a.ngi;
      programs = pick [ "mainProgram" "mainPackage" "packages" ] a.programs // {
        runtimes = {
          program = pick [ "enable" ] a.programs.runtimes.program;
          shell = pick [ "enable" ] a.programs.runtimes.shell;
        };
      };
      services = {
        components = lib.mapAttrs (_: component: {
          endpoints = endpoints component.endpoints;
          secrets = lib.mapAttrs (
            _:
            pick [
              "value"
              "description"
            ]
          ) component.secrets;
        }) a.services.components;
        resources = lib.mapAttrs (_: resource: {
          inherit (resource) enable;
          endpoints = endpoints resource.endpoints;
        }) a.services.resources;
        reverseProxy = {
          inherit (a.services.reverseProxy) enable;
          endpoint = endpoint a.services.reverseProxy.endpoint;
        };
        runtimes = {
          container = pick [ "enable" ] a.services.runtimes.container;
          nixos = pick [ "enable" ] a.services.runtimes.nixos // {
            # NixOS options of the app which deployments can set.
            deployOptions = lib.mapAttrsToList (name: setting: {
              name = "forge.apps.${a.name}.${name}";
              inherit (setting) description;
            }) (deploySettings a);
          };
        };
      };
    };

  pkg =
    p:
    pick [
      "pname"
      "outputName"
      "description"
      "longDescription"
      "version"
      "homePage"
      "mainProgram"
      "license"
      "recipePath"
      "broken"
      "unfree"
    ] p
    // {
      maintainers = maintainers p.maintainers;
    };
in
forgeConfig:
# Replace derivations with their name and version, and drop Nix context of
# strings. Otherwise, building this file would build apps and packages.
scrubNixContext (
  pick [ "repositoryUrl" "nixosStateVersion" ] forgeConfig
  // {
    categories = lib.mapAttrs (
      _:
      pick [
        "name"
        "description"
      ]
    ) forgeConfig.categories;
    apps = lib.mapAttrs (_: app) forgeConfig.apps;
    pkgs = lib.mapAttrs (_: pkg) forgeConfig.pkgs;
  }
)
