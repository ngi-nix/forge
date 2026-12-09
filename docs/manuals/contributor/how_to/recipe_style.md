# Recipe style

App and package recipes follow the same style, so they are easy to read and
review. `nix fmt` formats whitespace. `forge-lint` checks the order of
attributes, blank lines and nesting described below, in the recipe of an
application (`recipes/apps/<app-name>/recipe.nix`), or of all applications:

```bash
forge-lint <app-name>
forge-lint --all
```

It prints `<file>:<line>: <rule>: <message>` for each violation. With `-v`,
it also prints an example of the bad and the good style. To skip the
checks of a block, put the `# forge-lint: ignore` comment right above it.

## Recipe

Separate the `pkgs.<name>` and `apps.<name>` blocks of a recipe with a blank
line.

Start the `let` of an app recipe with the app and the usage snippets:

```nix
let
  app = config.apps.<app-name>;
  usageSnippets = forge-lib.snippets.usage app;
in
```

## App

Write the attributes of `apps.<name>` in this order:

1. Header, without blank lines between them: `displayName`, `description`,
   `categories`, `longDescription`, `usage`, `maintainers`, `broken`, `unfree`.
2. Each after a blank line: `icon`, `data`, `links`, `ngi.grants`, `programs`,
   `parameters`, `services`, `test`.

Write tests by runtime, with dotted paths: `test.programs` and `test.services`.

```nix
apps.example = {
  displayName = "Example";
  description = "Example application.";
  categories = with forge-lib.categories; [ Development ];
  usage = ''
    First, ${usageSnippets.run-shell}.
  '';

  icon = ./icon.svg;

  links = {
    website = "https://example.org";
  };

  ngi.grants = {
    Commons = [ "Example" ];
  };

  programs = {
    packages = [ pkgs.example ];
    runtimes.shell.enable = true;
  };

  test.programs.script = ''
    example --version
  '';
};
```

## Package

Write the attributes of `pkgs.<name>` in this order:

1. Header, without blank lines between them: `version`, `description`,
   `homePage`, `mainProgram`, `license`, `inherit`, `broken`, `unfree`.
2. Each after a blank line: `source`, `build`, `test`.

Write `build` with dotted paths, e.g. `build.builders.<builder> = { ... };`.

## Programs and services

Write the attributes of these blocks in this order:

- `programs`: `mainPackage`, `packages`, `runtimes`.
- `services`: `components`, `resources`, `runtimes`.
- Service component: `process`, `secrets`, `endpoints`, `healthcheck`,
  `dependsOn`.
- `process`: `configData`, `command`, `argv`, `environment`, `preStart`,
  `packages`, `user`.

Nesting:

- Write `programs.runtimes` with dotted paths: `runtimes.shell.enable = true;`.
- Write each component with a dotted path: `components.<name> = { ... };`.
- Write `process` and `services.runtimes` as one nested block each.

In these blocks, separate multi-line values with a blank line. Keep
consecutive single-line attributes together:

```nix
services = {
  components.web = {
    process = {
      command = pkgs.example;
      argv = [ "serve" ];
    };

    endpoints.web.port = 8080;
    dependsOn = [ "database" ];
  };

  runtimes = {
    container.enable = true;
    nixos.enable = true;
  };
};
```

Other values, like `ngi.grants`, builder arguments or NixOS configuration, are
not checked.

## Ports

In the `usage` and `test` text of an app with services, don't hard-code ports
like `localhost:8080`. Use the parameters in tests and the forwarded ports of
the endpoints in the usage:

```nix
test.services.script = ''
  curl localhost:${toString app.parameters.port}
'';
```

## Content checks

`forge-lint --content` (or `-c`) also checks the evaluated configuration of the
application:

- `missing-test`: programs without `test.programs.script`, or services without
  `test.services.script`.
- `missing-metadata`: no `icon`, `categories` or `links.docs`.
- `endpoint-port`: endpoint port which is not a parameter, so users can't
  change it.

```bash
forge-lint --content <app-name>
forge-lint --content --all
```
