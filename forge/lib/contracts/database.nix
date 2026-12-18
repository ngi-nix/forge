# Database of the app.
#
# Providers (`services/databases/postgresql.nix`), one server per engine per
# app, each request with its own database and user:
#
# - NixOS (VM, tests and deployment): Unix socket, `peer` authentication as the
#   user of the owner component.
# - Container: TCP in the private network of the app, `trust` authentication.
{ lib, mkContract }:
mkContract {
  name = "database";
  description = "database";

  request =
    { defaultOwner, ... }:
    {
      options = {
        type = lib.mkOption {
          type = lib.types.enum [ "postgresql" ];
          description = "Database engine.";
          example = "postgresql";
        };

        owner = lib.mkOption {
          type = lib.types.str;
          default = defaultOwner;
          defaultText = lib.literalMD "the service component, if the app has only one";
          description = ''
            Service component which owns the database. On NixOS, it connects as the
            database user of the same name, authenticated by its system user.
          '';
          example = "my-service";
        };
      };
    };

  result =
    {
      config,
      request,
      instanceName,
      ...
    }:
    let
      # Placeholder of a runtime value of the database (see `services.runtimeValues`).
      placeholder = field: "@databases.${instanceName}.${field}@";
    in
    {
      options = {
        name = lib.mkOption {
          type = lib.types.strMatching "[A-Za-z0-9_-]+";
          readOnly = true;
          default = instanceName;
          description = "Name of the database. Only letters, digits, `_` and `-` are allowed.";
        };

        user = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = request.owner;
          defaultText = lib.literalExpression "request.owner";
          description = "Database user, named after the owner component.";
        };

        port = lib.mkOption {
          type = lib.types.port;
          readOnly = true;
          default = 5432;
          description = "Port of the database server.";
        };

        host = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = placeholder "host";
          defaultText = lib.literalExpression ''"@databases.<name>.host@"'';
          description = ''
            Host of the database server: the socket directory on NixOS
            (`/run/postgresql`), the host name in a container.

            The value is a placeholder, replaced by the runtime in `process.argv`,
            `process.environment` and in the `configData` files.
          '';
        };

        url = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = placeholder "url";
          defaultText = lib.literalExpression ''"@databases.<name>.url@"'';
          description = ''
            Connection URL of the database:

            - NixOS: `postgresql:///<name>?host=/run/postgresql&user=<user>`
            - Container: `postgresql://<user>@postgresql:5432/<name>`

            The value is a placeholder, replaced by the runtime in `process.argv`,
            `process.environment` and in the `configData` files.
          '';
          example = "postgresql:///my-db?host=/run/postgresql&user=my-service";
        };
      };
    };
}
