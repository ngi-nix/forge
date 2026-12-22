# How to test

## Forge backend

Backend Forge tests are implemented in `tests/` directory and run as flake
checks.

App tests (`tests/apps/`):

- `tests-apps-eval` checks app configuration without building any app:
  assertions for wrong recipes, option types, computed values and flake
  outputs (`tests/apps/eval.nix`). It runs in seconds.
- `tests-apps-features` runs a test app which uses all features of services
  (`tests/apps/fixtures/features/recipe.nix`) in container and NixOS runtimes.
- `tests-apps-deployment` deploys the same app with its NixOS module, as on a
  real server (`tests/apps/deployment.nix`).

Package tests (`tests/pkgs/`):

- `tests-pkgs-eval` checks package configuration without building any
  package: assertions, warnings, option types, sources, builders, test runners,
  unfree packages and flake outputs (`tests/pkgs/eval.nix`). It runs in
  seconds.
- `tests-pkgs-features` builds a test package which uses features of package
  builds (`tests/pkgs/fixtures/features/recipe.nix`) and runs its test with
  bash runner.
- `tests-pkgs-features-nixos` runs the same test with NixOS runner.

To run tests, enter a project development environment first:

```bash
nix develop
```

Then, run all tests:

```bash
test-backend
```

Run only selected tests, or all tests of a group (`apps` or `pkgs`):

```bash
test-backend apps-eval
test-backend apps-features apps-deployment
test-backend apps
test-backend pkgs
```

::: {note} `test-backend` is a shell wrapper around
`nix build .#checks.<system>.tests-<name> --print-build-logs`.
:::

## Forge UI

To run tests, enter a project development environment first:

```bash
nix develop
```

Run basic tests using [Playwright](https://playwright.dev/):

```bash
test-ui
```

::: {note} `test-ui` is a shell wrapper around `playwright test -c ui/tests/e2e`
without any extra arguments forwarded to that command.

:::

### Advanced test configuration

- Run tests only using specific browser

```bash
test-ui --project=chromium
test-ui --project=firefox --project=mobile
```

### Notes

- Always use `data-testid` HTML attributes for stable test selectors.
