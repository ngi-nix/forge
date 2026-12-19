{
  lib,
  ...
}:
{
  imports = [ ./apps/outputs.nix ];

  options.forge = lib.mkOption {
    type = lib.types.submoduleWith {
      modules = [
        (
          { specialArgs, extendModules, ... }@forgeArgs:
          {
            config = {
              # Convenient alias to use `apps` instead of `config.apps`
              _module.args.apps = forgeArgs.config.apps;

              # Evaluate all recipes again, so that the recipe of the app,
              # which reads its parameters from `config.apps.<name>`,
              # gets the new values.
              appWithParameters =
                name: parameters:
                (extendModules {
                  modules = [
                    {
                      apps.${name} = {
                        parameters = lib.mapAttrs (_: value: { value = lib.mkForce value; }) parameters;
                        overriddenParameters = parameters;
                      };
                    }
                  ];
                }).config.apps.${name};
            };
            options.appWithParameters = lib.mkOption {
              type = lib.types.raw;
              internal = true;
              readOnly = true;
              description = "Function returning the app `name` with the `parameters` set.";
            };
            options.apps = lib.mkOption {
              default = { };
              description = "Applications indexed by their `name`.";
              type = lib.types.attrsOf (
                lib.types.submoduleWith {
                  specialArgs = specialArgs // {
                    enable = forgeArgs.config.enable;
                    forgeOptions = forgeArgs.options;
                  };
                  modules = [ ./apps/app.nix ];
                }
              );
            };
          }
        )
      ];
    };
  };

}
