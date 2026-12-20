{ config, lib, ... }:
{
  options = {
    value = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.oneOf [
          lib.types.str
          lib.types.int
          lib.types.bool
        ]
      );
      description = ''
        Value of the parameter.

        If `environment` is `true`, this is the default value of the environment
        variable, and `null` does not set the variable.
      '';
      example = 8080;
    };
    description = lib.mkOption {
      type = lib.types.str;
      description = "Description of the parameter.";
      example = "Port of the web interface.";
    };
    environment = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether all services of the app get the parameter as an environment
        variable. The name of the parameter is the name of the variable.

        The user of a built service can change the value of the variable at
        run time, with `podman run -e` or, on NixOS, in the file
        `/etc/forge/<app>/parameters.env`. Thus, the recipe must use
        the variable, and not the value of the parameter, to configure the
        service. For example, use `$NAME` in `process.argv`. The parameter is
        not in `app.parameters`.
      '';
      example = true;
    };
    type = lib.mkOption {
      type = lib.types.enum [
        "string"
        "integer"
        "boolean"
      ];
      default =
        if lib.isBool config.value then
          "boolean"
        else if lib.isInt config.value then
          "integer"
        else
          "string";
      defaultText = lib.literalMD "the type of `value`, or `\"string\"` if `value` is `null`";
      description = "JSON Schema type of the environment variable.";
    };
    enum = lib.mkOption {
      type = lib.types.nullOr (lib.types.listOf lib.types.str);
      default = null;
      description = "Permitted values of a parameter of type `string`.";
    };
  };
}
