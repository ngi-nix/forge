# How to create an application recipe

::: {important}
For the list of all available configuration options for application recipes,
see the
[application options reference](https://ngi.nixos.org/recipe/options?s=apps).
:::

Before writing a recipe, spend some time understanding the software:

- Does it provide any GUI or CLI programs?
- Does it run any services?
- Does it depend on any external services (for example, a database)?

## Recipe file

Create the application recipe directory and recipe file:

```bash
mkdir recipes/apps/<app-name>
touch recipes/apps/<app-name>/recipe.nix
```

Add the recipe file to Git:

```bash
git add recipes/apps/<app-name>/recipe.nix
```

::: {important}
Nix can only see files tracked by Git. If the file is not added to Git, the
recipe will not be recognized.
:::

## Metadata

Start the recipe with the following content:

````nix
{
  pkgs,
  ...
}:

{
  apps.app-name = {    # lowercase with hyphens
    displayName = "My App";
    description = "Short description of the app.";
    usage = ''
      Usage instructions in markdown format.

      ```bash
      echo "with syntax highlighting"
      ```
    '';

    # More configuration to be added here.
    # ...
  };
}
````

::: {important}
Ensure that the remainder of the application recipe is done within the `apps.app-name` block to avoid nasty infinite recursion errors.
:::

### Links

Add a
[`links`](https://ngi.nixos.org/recipe/options?p=apps&p=pkgs&s=apps.%3Cname%3E.links)
block that contains URLs to the project source, website, and documentation.

```nix
links = {
  website = "https://www.example.com";
  docs = "https://docs.example.com";
  source = "https://github.com/example/app";
};
```

### NGI grants

If the project is
[supported by an NGI grant via NLnet](https://nlnet.nl/project/),
add a `grants` block.

In the Forge, we track: `Commons`, `Core`, `Entrust` and `Review` grants.
While the first three are current fund themes, `Review` encompasses all
non-current NGI funds (e.g. Assure, Discovery, PET, ...).

See [NLnet - Thematics Funds](https://nlnet.nl/themes/) for more information and
search in [NLnet project page](https://nlnet.nl/project/index.html) to find
grants assigned to a particular project.

```nix
ngi.grants = {
  Commons = [
    "Example 1"
    "Example 2"
  ];
  Core = [
    "Example 1"
    "Example 2"
  ];
};
```

### Icon

Add a custom icon if one is available. Otherwise, a fallback icon will be used.

```nix
icon = ./icon.svg;
```

::: {note}
Hexagonal icons for NLnet-supported projects can be found in the [NLnet Hex Gallery](https://nlnet.nl/gallery/hex.html) (designed by NLnet and Gust).
These designs are adaptations of the upstream projects' logos and are [licensed](https://nlnet.nl/officehour/#:~:text=What%20is%20the%20license%20of%20the%20nice%20hexagon%20stickers) the same as the original logo.
:::

### Screenshots

Use `screenshots` option to add screenshots to the application details page.

Screenshots can be automatically detected and configured if
[AppStream metainfo file](https://www.freedesktop.org/software/appstream/docs/chap-Metadata.html)
is present in the package or package source using following command:

```bash
forge-screenshots <app-name>
```

The command downloads the screenshots, converts them to WebP images in a
`screenshots` directory next to the recipe and creates screenshots configuration
in a `screenshots.nix` file next to the recipe.
Add the new files to Git (`git add`), so that Nix can use them.
An automated weekly workflow keeps the screenshots up to date.

It is also possible to add screenshots manually. Please use only images from
official upstream sources. Put image files in a `screenshots` directory next to
the recipe, and add them to Git.

```nix
{
  apps.<app-name>.screenshots = [
    ./screenshots/main.png
    {
      file = ./screenshots/settings.png;
      caption = "Settings window.";
    }
  ];
}
```

## Parameters

Use the `parameters` option to let users customize the application
configuration, for example its port. Each parameter has a default `value` (a
string, an integer or a boolean) and a `description`. In the recipe, reference
the value of a parameter as `app.parameters.<name>`:

```nix
{
  config,
  ...
}:

let
  app = config.apps.my-app;
in
{
  apps.my-app = {
    parameters = {
      port = {
        value = 8080;
        description = "Port of the web interface.";
      };
    };

    services.components.my-app = {
      process.environment.MY_APP_PORT = app.parameters.port;
      endpoints.web.port = app.parameters.port;
    };
  };
}
```

To put parameters into a configuration file, write `@<parameter>@` placeholders
in the file and list the parameters in `parameters` of the `process.configData`
file. Placeholders are replaced when the app is built, and any placeholder left
in the file fails the build:

```nix
# my-app.toml
# port = @port@

services.components.my-app = {
  process.configData."my-app.toml" = {
    source = ./my-app.toml;
    path = "my-app.toml";
    parameters = [ "port" ];
  };
};
```

Users can change the application parameters with the `override` function of the
application output. It accepts only the parameters that the recipe sets, with
the same type.

```nix
# In a flake with NGI Forge as the `ngi-forge` input
ngi-forge.packages.${system}.apps.my-app.override { port = 9090; }
```

In a flake which imports the NGI Forge flake module (for example a
[deployment configuration](../../user/deployment.md)), the applications are
configured in the flake itself, so set the value of the parameter instead. The
recipe sets the value too, hence `lib.mkForce`.

```nix
forge.apps.my-app.parameters.port.value = lib.mkForce 9090;
```

On the command line, use the `forge` command. It takes the same application
outputs as `nix run .#apps.my-app.<output>`, and converts each value to the type
of the parameter. Options after `--` are passed to Nix.

```bash
# From local source code
nix run .#forge -- run my-app.container --set port=9090
nix run .#forge -- build my-app.vm --set port=9090
nix run .#forge -- eval my-app.config.parameters --set port=9090 -- --json
nix run .#forge -- shell my-app --set port=9090

# Or from GitHub
nix run github:ngi-nix/forge#forge -- run my-app.container --set port=9090
```

### Runtime parameters

The `override` function and the `forge` command rebuild the application. To let
users change a parameter without a rebuild, set `runtime = true` in the
parameter, and use its value at runtime, `app.runtimeParameters.<name>`. Each is
a reference to an environment variable, eg. `${FORGE_PARAMETER_DB_NAME}` for the
`dbName` parameter:

- in `process.argv` and `process.environment`, where it is expanded when the
  service starts
- in `process.configData` files, as `@<name>@` with the parameter listed in
  `runtimeParameters` of the file
- in scripts of the service, like `process.preStart`, as the environment
  variable itself (eg. `"$FORGE_PARAMETER_DB_NAME"`)

```nix
parameters = {
  dbName = {
    value = "my-app";
    description = "Name of the database.";
    runtime = true;
  };
  debug = {
    value = false;
    description = "Enable debug logging.";
    runtime = true;
  };
};

services.components.my-app = {
  process.argv = [ "--database" app.runtimeParameters.dbName ];
  process.environment.MY_APP_DEBUG = app.runtimeParameters.debug;
  process.configData."my-app.toml" = {
    text = ''
      database = "@dbName@"
    '';
    path = "my-app.toml";
    runtimeParameters = [ "dbName" ];
  };
};
```

If the variable is not set when the service starts, the value of the parameter
is used. Users set the variables in the environment of the container runtime,
or in the `/etc/forge/<app-name>/parameters.env` file of the NixOS runtime (see
[deployment](../../user/deployment.md)):

```bash
FORGE_PARAMETER_DB_NAME=example nix run .#apps.my-app.container
```

Runtime parameters configure the application, not its infrastructure: ports,
endpoints, health checks, resources and `usage` are configured when the
application is built, with `app.parameters.<name>`. Don't set `runtime = true`
in parameters used there (eg. ports): a parameter with `runtime = true` is only
in `app.runtimeParameters`, and the other parameters are only in
`app.parameters`. A health check which uses `app.runtimeParameters` is an error.
To use the default value of a runtime parameter in the recipe, eg. in `usage` or
in a test, put it in a `let` binding, and use it as the `value` too.

#### When parameters are substituted

Each parameter is substituted in one phase only: `app.parameters.<name>` when
the application is built, and `app.runtimeParameters.<name>` (with
`runtime = true`) when the service starts.

**`runtime = false`** (default): Nix puts the value of the parameter wherever the
recipe uses `app.parameters.<name>`, eg. in `process.argv`,
`process.environment`, endpoints and health checks. In the `configData` files
with the parameter in `parameters`, `@<name>@` is replaced with the value, and
the file is in the Nix store. Changing the value rebuilds the application
(`override`, `forge --set` or `lib.mkForce` in a NixOS configuration). The
parameter has no environment variable.

**`runtime = true`**: when the application is built, Nix puts the reference to
the environment variable (eg. `${FORGE_PARAMETER_DB_NAME}`) wherever the recipe
uses `app.runtimeParameters.<name>`, and in the `configData` files with the
parameter in `runtimeParameters`. The value of the parameter is the default value
of the variable. Each time the service starts:

1. If the variable is not set, it is set to its default value.
1. The references in `process.argv` are expanded.
1. The variables of `process.environment` with references are set with the
   references expanded.
1. The `configData` files with `runtimeParameters` are copied, readable only by
   the service, and the references in them are replaced with the values. Then,
   the secrets are put into them.
1. Scripts of the service, like `process.preStart`, read the variable itself.

Users set the variables in the runtimes:

| Runtime             | Where                                           | Applied                         |
| ------------------- | ----------------------------------------------- | ------------------------------- |
| container (compose) | environment of `nix run .#apps.<app>.container` | the containers are recreated    |
| container (podman)  | `podman run -e FORGE_PARAMETER_<NAME>=value`    | in a new container              |
| NixOS               | `/etc/forge/<app>/parameters.env`               | `systemctl restart <component>` |

A container keeps its environment, hence a service restarted in the same
container keeps the value. `override` and `forge --set` also work with runtime
parameters: they rebuild the application with another default value, which a
value set at runtime replaces.

## Programs

Add a `programs` block if the application provides GUI or CLI programs.

### Runtimes

Forge supports two program runtimes.

#### "program" runtime

The _program_ runtime is suitable for a single-executable GUI program, which is
launched automatically when the runtime command is executed.

```nix
programs = {
  runtimes.program.enable = true;
  mainPackage = pkgs.package-gui;  # launched automatically
};
```

Launch a program using the _program_ runtime:

```bash
nix run .#apps.<app-name>.program
```

#### "shell" runtime

The _shell_ runtime drops the user into a shell environment where one or more
GUI or CLI programs are available. Programs must be launched manually.

```nix
programs = {
  runtimes.shell.enable = true;
  packages = [
    pkgs.package-gui  # GUI program available in the shell environment
    pkgs.package-cli  # CLI program available in the shell environment
  ];
};
```

Enter the _shell_ runtime environment and run a program:

```bash
nix shell .#apps.<app-name>

program-cli
```

## Services

Add a `services` block if the application provides services. It can contain
one or more _service components_.

Start with runtime-independent service configuration. The only required option
is `process.command`, which specifies the executable to start the service.

Additional arguments are passed using the `process.argv` option.

Services typically also need a configuration file, which can be supplied
via the `process.configData` option. Configuration files are installed
to `$XDG_CONFIG_HOME` directory, which can be referenced directly in
`process.argv`.

```nix
services = {
  components.my-service = {
    process.command = pkgs.package;
    process.argv = [ "--config" "$XDG_CONFIG_HOME/service.toml" ];
    process.configData."service.toml" = {
      source = ./service.toml;
      path = "service.toml";
    };
  };
};
```

Additionally, environment variables can be used to configure the service using
the `process.environment` option.

```nix
services = {
  components.my-service = {
    ...
    process.environment = {
      LOG_LEVEL = "info";
    };
    ...
  };
};
```

Service user and state directory (persistent data directory) are automatically
created and managed by Forge but can be customized using `process.user` and
`process.stateDir` options if required.

```nix
services = {
  components.my-service = {
    ...
    process.user = "root";
    process.stateDir = "/var/lib/foo";
    ...
  };
};
```

Endpoints exposed to the users of the app must be described using the
`endpoints` option. Each endpoint is named and has a `port`, a transport-level
`protocol` (`tcp` - default, or `udp`) and an application-level `appProtocol`
(`http` - default, or any other protocol name such as `https`, `websocket` or
`postgresql`). Ports used only between the components and resources of the app
must not be configured as endpoints.

Endpoints are forwarded to the host by the _container_ runtime and when a
_nixos_ system is launched in a VM, and they are opened in the firewall of
deployed machines. The host port is the same as the endpoint `port`, except
for privileged ports (below 1024), which are forwarded to `10000 + port` (for
example `443` is forwarded to `10443`). Privileged ports can't be bound on the
host without root permissions, and the `10000` offset keeps the forwarded ports
clear of the
[ephemeral port range](https://www.rfc-editor.org/rfc/rfc6335#section-6).
Forwarded ports which are
[blocked by the web browsers](https://fetch.spec.whatwg.org/#port-blocking)
are moved to the next unblocked port (for example `80` is forwarded to `10081`,
because `10080` is blocked, and `6000` is forwarded to `6001`).
The host port can be changed using the endpoint `forwardedPort` option, which
doesn't accept the ports blocked by the web browsers.

```nix
services = {
  components.my-service = {
    ...
    endpoints = {
      web.port = 8080;
      events = {
        port = 8081;
        appProtocol = "websocket";
      };
    };
    ...
  };
};
```

Endpoints can be referenced by name, for example in the `usage` text:

```nix
let
  app = config.apps.my-app;
in
{
  apps.my-app = {
    usage = ''
      Web interface: http://localhost:''${toString app.services.components.my-service.endpoints.web.forwardedPort}
    '';
  };
}
```

A pre-start script can be configured using the `process.preStart` option. The
pre-start script runs before service startup, including restarts. This is useful
for tasks like database migrations.

```nix
services = {
  components.my-service = {
    ...
    process.preStart = ''
      program makemigrations && program migrate
    '';
    ...
  };
};
```

Dependencies between multiple services (service components) can be configured
using the `dependsOn` option.

```nix
services = {
  components.my-service-A = {
    ...
    ...
  };
  components.my-service-B = {
    ...
    dependsOn = [ "my-service-A" ];
    ...
  };
};
```

### Secrets

Secrets of a service component, like passwords, tokens or keys, are configured
using the `secrets` option. Each secret has an insecure default `value`.

Outputs for trying out the application (containers, the NixOS VM and tests) use
default secrets. NixOS deployments generate random secrets instead.

Each secret is available for service to read from
`$CREDENTIALS_DIRECTORY/<secret>` file. If `environment` is set, the secret is
also exported in this environment variable.

```nix
services = {
  components.my-service = {
    ...
    secrets.secret-key = {
      value = "insecure-default-key-change-in-production";
      description = "Secret key for signing session cookies.";
      environment = "SECRET_KEY";
    };
  };
};
```

Secrets are also available in the `process.preStart` script, for example to
create a default admin account on first start:

```nix
services = {
  components.my-service = {
    ...
    secrets.admin-password = {
      value = "insecure-default-password";
      description = "Password of the default admin account.";
    };

    process.preStart = ''
      if [ ! -e /var/lib/my-service/db.sqlite ]; then
        my-service create-admin \
          --password "$(< "$CREDENTIALS_DIRECTORY"/admin-password)"
      fi
    '';
  };
};
```

If the application reads a secret only from its configuration file, put a
`__<secret-name>__` placeholder in the file and list the secret in `secrets` of
the `process.configData` file. Unlike `@<parameter>@` placeholders of
[parameters](#parameters), secrets are replaced only when the service starts. Before
each start, the file is copied, readable only by the service, and placeholders
are replaced with secrets:

```nix
# my-service.toml
# token = "__access-token__"

services = {
  components.my-service = {
    ...
    secrets.access-token = {
      value = "insecure-default-token";
      description = "Token for the administrative API.";
    };

    process.configData."my-service.toml" = {
      source = ./my-service.toml;
      path = "my-service.toml";
      secrets = [ "access-token" ];
    };
  };
};
```

Evaluation of the app fails if `secrets` lists a secret which the component
doesn't have, or if the file has a placeholder of a secret which is not in
`secrets`.

> [!WARNING]
> Default secret values are stored in the Nix store and are readable by all users.

Default secrets are not used for production NixOS deployments. Instead, each
secret which is not set by a secrets manager is generated automatically on first
boot of the machine, using its `generator` (`openssl rand -hex 32` by default). See
[application secrets](../../user/deployment.md#application-secrets) in the
deployment manual. Set `generator` if the application expects a specific format
of the secret:

```nix
secrets.secret = {
  value = "aW5zZWN1cmUtZGVmYXVsdA=="; # base64 of "insecure-default"
  description = "Base64 encoded secret for signing login cookies.";
  # 16 random bytes, base64 encoded
  generator = "${pkgs.openssl}/bin/openssl rand -base64 16";
};
```

### Health checks

A health check can be configured for a service component using the `healthcheck`
option. When enabled, dependent services wait for the component to become healthy
before starting.

The `test` command is executed directly (no shell) so binary paths must be
fully specified. Use string interpolation to reference Nix store paths.
Add the packages of the `test` command to `packages`, so that the container
image contains them.

```nix
services = {
  components.my-service-A = {
    process = {
      ...
    };

    healthcheck = {
      enable = true;
      test = [ "${lib.getExe pkgs.curl}" "-fs" "http://localhost:8080/health" ];
      packages = [ pkgs.curl ];
      interval = "3s";
      timeout = "3s";
      startPeriod = "10s";
      retries = 10;
    };
  };
};
```

### Additional resources

Additional resources required by services - such as a database or a cache
can be configured using the `resources` option.

Resources are shared by all service components and start before the components.

```nix
services = {
  components.my-service = {
    ...
    process.command = pkgs.my-service;
    ...
  };

  resources.database.nixosConfig = {
    services.postgresql.enable = true;
  };
};
```

Resources are enabled by default. A resource can be disabled, for example when
the application should use an external database instead:

```nix
services.resources.database.enable = false;
```

### Reverse proxy

Endpoints of the service components (or resources) can be served over Nginx
reverse proxy when `proxy.path` is set.

```nix
services = {
  components.web = {
    ...
    endpoints.web = {
      port = 5000;
      proxy.path = "/";
    };
  };

  components.api = {
    ...
    endpoints.api = {
      port = 5001;
      # Proxy `/api/items` to `/items` of the api component
      proxy.path = "/api/";
      proxy.stripPrefix = true;
    };
  };
};
```

The proxy runs as the `reverse-proxy` resource (the name is reserved), in both
_container_ and _nixos_ runtimes, and starts after all components. It exposes
the `https` endpoint (port 443). Proxied endpoints are internal:
they are not forwarded to the host and not opened in the NixOS firewall.

In containers, NixOS VM and tests, the proxy uses a self-signed
certificate for `localhost`. Deployments set their domain with the
`forge.apps.<app-name>.reverseProxy.domain` NixOS option, and get a Let's
Encrypt certificate for it (see the
[deployment manual](../../user/deployment.md#reverse-proxy)).

Proxy passes the `Host` header with the port of the request, and the
`X-Forwarded-*` headers. Components which need their public URL (e.g. for base
URL, allowed hosts or `Origin` checks) can use the values of
read-only `services.reverseProxy` options:

| Value          | NixOS deployment   | Containers and NixOS VM              | NixOS tests         |
| -------------- | ------------------ | ------------------------------------ | ------------------- |
| `publicUrl`    | `https://<domain>` | `https://localhost:<forwarded port>` | `https://localhost` |
| `publicDomain` | `<domain>`         | `localhost`                          | `localhost`         |

Domain is known only in the runtime, so these values are placeholders (e.g.
`@reverseProxy.publicUrl@`). They are replaced during runtime in `process.argv`,
in `process.environment` and in the `configData` files:

```nix
process = {
  argv = [
    "--base-url"
    app.services.reverseProxy.publicUrl
  ];

  environment.PUBLIC_URL = app.services.reverseProxy.publicUrl;

  # `Hostname: @reverseProxy.publicDomain@` in `example.conf`
  configData."example.conf" = {
    source = ./example.conf;
    path = "example.conf";
  };
};
```

Use `services.reverseProxy.localUrl` (`https://localhost:<forwarded port>`) in
the `usage` text, with the `self-signed-certificate` usage snippet:

```nix
let
  usageSnippets = forge-lib.snippets.usage app;
in
''
  Web interface: ''${app.services.reverseProxy.localUrl}

  ''${usageSnippets.self-signed-certificate}
''
```

### Runtimes

Forge supports two service runtimes. At least one runtime must be enabled to
start the service.

Each runtime provides a `setup` option for configuring a one-time preparation script
at startup — for example, to create directory structures or copy configuration files.

#### "container" runtime

The _container_ runtime runs each service component in a separate container
using a Podman Compose file automatically generated from the recipe
configuration. A generated script is the container entrypoint. It restarts the
service after a failure and stops the service when the container stops.

Each _component_ runs in separate single-process container, while _resources_
run in a full NixOS systemd container.

Both _components_ and _resources_ can be extended with container
runtime-specific configuration.

Enable the runtime, configure a setup script and resource configuration:

```nix
services = {
  components.my-service = {
    ...
  };

  runtimes.container = {
    enable = true;

    components.my-service.setup = ''
      mkdir /var/lib/my-service/data
    '';

    resources.database.nixosConfig = {
      services.postgresql.enableTCPIP = true;
    };
  };
};
```

Run a configured service in bubblewrap:

```bash
nix run .#apps.<app-name>.services.my-service
```

The service runner prints the configuration files and the command that it uses
to start the service.

Example of the output:

```bash
nix run .#apps.tau.services.tau-tower

Config: tau/tower.toml -> /nix/store/l8w2spmpwm1cif4wsnjajr4q39287k2w-config.toml
Running: /nix/store/vgi1b5730cvdpv72iddlc3w1di0bsy0k-tau-tower-0.2.2-beta-unstable-2026-03-14/bin/tau-tower
```

::: {note}
This command is intended for quick iteration during application recipe
development. The service runs inside a bubblewrap sandbox without user namespace
support, so operations requiring user or group management — such as `chown
user:user` — will fail.
:::

Inspect bubblewrap command:

```bash
cat $(nix build .#apps.<app-name>.services.<service> --no-link --print-out-paths)/bin/<app-name>-<service>-sandbox
```

When services work as expected, run the entire application in containers:

```bash
nix run .#apps.<app-name>.container
```

#### Debugging

Build container artifacts (required for next steps):

```bash
nix build .#apps.<app-name>.container --out-link build-container
```

Inspect run scripts:

```bash
tree ./build-container/
```

Inspect compose file:

```bash
podman-compose -f ./build-container/<app-name>/compose.yaml config
```

Inspect container image:

```bash
./build-container/bin/build-oci-images

podman load < <service-name>.tar
podman inspect localhost/<service-name>
```

Inspect a running container:

```bash
nix run .#apps.<app-name>.container
podman inspect <app-name>_<TAB>
```

Inspect service in a running container:

```bash
nix run .#apps.<app-name>.container
podman-compose -f build-container/<service-name>/compose.yaml exec <service-name> sh

# Run commands in container
# ...
```

#### "nixos" runtime

The _nixos_ runtime runs all services inside a NixOS machine. Each service
component maps to a systemd unit.

All _components_ and _resources_ are running in a single NixOS system.

Components, resources, and the NixOS system itself can be extended with
runtime-specific configuration using the `nixosConfig` option.

Enable the runtime, configure a setup script, and add resource configuration:

```nix
services = {
  components.my-service = {
    ...
  };

  runtimes.nixos = {
    enable = true;

    setup = ''
      mkdir /var/lib/my-service/data
    '';

    nixosConfig = {
      services.postgresql.authentication = ''
        local all all trust
      '';
    };
  };
};
```

Run the application in a NixOS VM:

```bash
nix run .#apps.<app-name>.vm
```

#### Debugging

Build VM artifacts (required for next steps):

```bash
nix build .#apps.<app-name>.vm --out-link build-vm
```

Inspect run scripts:

```bash
tree ./build-vm/
```

Inspect service in a running VM:

```bash
nix run .#apps.<app-name>.vm

# Run commands in VM
journalctl --unit <service-name>.service
systemctl show <service-name>.service
```

## Tests

Add test scripts to verify that programs and services work correctly:

```nix
test.programs = {
  script = ''
    program --help | grep "Usage: program"
  '';
};

test.services = {
  script = ''
    curl="curl --retry 5 --retry-max-time 120 --retry-all-errors"

    $curl --location localhost:8180 | grep --quiet "My App" >/dev/null
  '';
};
```

Run all tests:

```bash
nix build .#apps.<app-name>.test --print-build-logs
```

Run program test:

```bash
nix build .#apps.<app-name>.test-programs --print-build-logs
```

Run service test:

```bash
nix build .#apps.<app-name>.test-services-container --print-build-logs
nix build .#apps.<app-name>.test-services-nixos --print-build-logs
```

## Re-exporting packages

If exposing a package already in nixpkgs, consider re-exporting the package using the new [`build.builders.identity`](https://ngi.nixos.org/recipe/options?p=apps&p=pkgs&q=identity#pkgs.%3Cname%3E.build.builders.identity.enable). This will allow the application to be accessed under the `pkgs` attribute path (i.e. `pkgs.<app-name>`). To do this, outside of the `apps.<app-name>` attribute set, add the following block:

```nix
pkgs.<app-name> = {
  build.builders.identity = {
    enable = true;
    derivation = pkgs.pkgsOriginal.<app-name>;
  };
};
```

::: {note}
`pkgs.pkgsOriginal` will always provide packages from the original source of the `pkgs` attribute set (nixpkgs in almost in all cases).
This is to clearly differentiate between packages provided in the forge (in `recipes/pkgs`), and packages from the original `pkgs`.
:::

## Examples

Browse the
[example application recipes](https://github.com/ngi-nix/forge/tree/master/templates/provider/recipes/apps),
or create your own Forge project to try them out:

```bash
nix flake init --template github:ngi-nix/forge#provider
```
