# Put values known only in the runtime into a service component.
#
# Replaces each `@<name>@` placeholder of a runtime value in `process.argv`,
# `process.environment` and in the `configData` files. A placeholder of an
# unknown runtime value is an error, except in the `configData` files of an app
# without runtime values (e.g. without the reverse proxy), which are not
# rewritten, nor checked.
#
# Each file is rewritten to a new store file, thus it must be a text file.
{
  lib,
  pkgs,

  app,
  # Domain and port on which users reach the reverse proxy in this runtime.
  domain,
  port,
}:
service:
let
  # Runtime values by name. Recipes use them through placeholders, which they
  # read from `services.reverseProxy` options.
  values = lib.optionalAttrs app.services.reverseProxy.enable {
    "reverseProxy.publicUrl" =
      "https://${domain}" + lib.optionalString (port != 443) ":${toString port}";
    "reverseProxy.publicDomain" = domain;
  };

  # Runtime values have a dot in the name, unlike parameters.
  placeholder = "@[A-Za-z0-9_-]+\\.[A-Za-z0-9_.-]+@";

  error =
    location:
    "${location} of the service component `${service.name}` contains a placeholder of an unknown runtime value. Available runtime values: ${
      if values == { } then "none" else lib.concatStringsSep ", " (lib.attrNames values)
    }.";

  placeholders = map (name: "@${name}@") (lib.attrNames values);

  replace =
    location: text:
    let
      result = lib.replaceStrings placeholders (lib.attrValues values) text;
    in
    assert lib.assertMsg (
      lib.length (lib.split placeholder result) == 1
    ) "${error location} Value: `${result}`.";
    result;

  replaceInFile =
    file:
    file
    // {
      # Named after the component, a store path name can't start with a dot.
      finalSource = pkgs.runCommandLocal "${service.name}-${baseNameOf file.path}" { } ''
        substitute ${lib.escapeShellArg "${file.finalSource}"} $out ${
          lib.escapeShellArgs (
            lib.concatLists (
              lib.mapAttrsToList (name: value: [
                "--replace-quiet"
                "@${name}@"
                value
              ]) values
            )
          )
        }
        if grep -E ${lib.escapeShellArg placeholder} $out >&2; then
          echo ${lib.escapeShellArg (error "`configData.\"${file.path}\"`")} >&2
          exit 1
        fi
      '';
    };
in
service
// {
  process =
    service.process
    // {
      argv = map (replace "`process.argv`") service.process.argv;
      environment = lib.mapAttrs (
        name: replace "`process.environment.${name}`"
      ) service.process.environment;
    }
    # Without runtime values, the files are not rewritten, nor checked.
    // lib.optionalAttrs (values != { }) {
      configData = lib.mapAttrs (_: replaceInFile) service.process.configData;
    };
}
