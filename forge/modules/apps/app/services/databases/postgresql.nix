# Provider of the `database` contract for PostgreSQL (see
# `forge/lib/contracts/database.nix`).
#
# Adds the `postgresql` resource, with a database and a user for each request.
# On NixOS, the owner components connect through the Unix socket, with `peer`
# authentication. In a container, they connect through the private network of
# the app, with `trust` authentication. The port of the server is not forwarded.
{
  config,
  forge-lib,
  lib,
  ...
}:
let
  databases = lib.filter (database: database.request.type == "postgresql") (
    lib.attrValues config.databases
  );

  enable = databases != [ ];

  # Host name of the resource, in the container network and in `/etc/hosts`
  # of NixOS.
  resourceName = "postgresql";

  socketDir = "/run/postgresql";

  owners = lib.unique (map (database: database.result.user) databases);
in
{
  options.result.postgresql = {
    resources = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.attrsOf (
        lib.types.submoduleWith {
          specialArgs = { inherit forge-lib; };
          modules = [ ../resources.nix ];
        }
      );
      default = lib.optionalAttrs enable {
        ${resourceName} = {
          nixosConfig = {
            services.postgresql = {
              enable = true;
              ensureDatabases = map (database: database.result.name) databases;
              ensureUsers = map (user: { name = user; }) owners;
            };
            # Each user owns its databases. `ensureDBOwnership` works only for
            # databases named after the user.
            systemd.services.postgresql-setup.script = lib.mkAfter (
              lib.concatMapStrings (database: ''
                psql -tAc ${lib.escapeShellArg ''ALTER DATABASE "${database.result.name}" OWNER TO "${database.result.user}";''}
              '') databases
            );
          };
        };
      };
      description = "The `postgresql` resource, if any database uses PostgreSQL.";
    };

    runtimeValues = lib.mkOption {
      internal = true;
      readOnly = true;
      type = lib.types.functionTo (lib.types.attrsOf lib.types.str);
      default =
        runtime:
        lib.listToAttrs (
          lib.concatMap (
            database:
            let
              inherit (database.result) name user port;
              prefix = "databases.${name}";
              values =
                if runtime == "container" then
                  {
                    host = resourceName;
                    url = "postgresql://${user}@${resourceName}:${toString port}/${name}";
                  }
                else
                  {
                    host = socketDir;
                    url = "postgresql:///${name}?host=${socketDir}&user=${user}";
                  };
            in
            lib.mapAttrsToList (field: value: lib.nameValuePair "${prefix}.${field}" value) values
          ) databases
        );
      description = "Runtime values of the PostgreSQL databases, for the runtime (`nixos` or `container`).";
    };
  };

  config = lib.mkIf enable {
    # Owner components start after their users and databases exist.
    runtimes.nixos.nixosConfig.systemd.services = lib.genAttrs owners (_: {
      after = [ "postgresql-setup.service" ];
      requires = [ "postgresql-setup.service" ];
    });

    runtimes.container.resources.${resourceName}.nixosConfig.services.postgresql = {
      enableTCPIP = true;
      # The private network of the app.
      authentication = ''
        host all all 0.0.0.0/0 trust
        host all all ::0/0 trust
      '';
    };
  };
}
