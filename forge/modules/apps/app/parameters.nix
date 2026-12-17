{
  lib,
  ...
}:
{
  options = {
    value = lib.mkOption {
      type = lib.types.oneOf [
        lib.types.str
        lib.types.int
        lib.types.bool
      ];
      description = "Value of the parameter.";
      example = 8080;
    };
    description = lib.mkOption {
      type = lib.types.str;
      description = "Description of the parameter.";
      example = "Port of the web interface.";
    };
    runtime = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether the parameter can be changed at runtime, without a rebuild (see
        `apps.<name>.runtimeParameters`).

        The parameter is then only in `app.runtimeParameters`, not in
        `app.parameters`. Set it only for parameters which configure the
        application, not its infrastructure, like ports, endpoints, health
        checks or resources.
      '';
      example = true;
    };
  };
}
