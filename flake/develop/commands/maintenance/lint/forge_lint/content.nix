# Applied by `forge-lint --content` to the `apps` output of the flake, with the
# names of the applications to check. Returns the data of each application
# that the content checks need.
apps: names:
let
  inherit (builtins)
    any
    attrValues
    filter
    isInt
    listToAttrs
    mapAttrs
    ;

  # The `apps` output also has other attributes, for example `system`.
  isApp = name: apps.${name}.forge._recipeType or null == "apps";

  enabled = runtimes: any (runtime: runtime.enable or false) (attrValues runtimes);

  info = config: {
    inherit (config) recipePath;
    programs = {
      enabled = enabled config.programs.runtimes;
      inherit (config.test.programs) script;
    };
    services = {
      enabled = enabled config.services.runtimes;
      inherit (config.test.services) script;
    };
    # Paths would be copied to the store by `toJSON`.
    hasIcon = config.icon != null;
    hasDocs = config.links.docs != null;
    categories = map toString config.categories;
    # Ports of the endpoints, by component and endpoint name.
    endpoints = mapAttrs (
      _: component: mapAttrs (_: endpoint: endpoint.port) component.endpoints
    ) config.services.components;
    parameterPorts = filter isInt (attrValues config.parameters);
  };
in
listToAttrs (
  map (name: {
    inherit name;
    # The flake does not allow unfree applications, and their `config` is
    # replaced with a derivation that warns about it.
    value = if apps.${name}.forge.unfree then { unfree = true; } else info apps.${name}.config;
  }) (filter isApp names)
)
