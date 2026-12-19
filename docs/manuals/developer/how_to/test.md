# How to test

## Forge backend

Three types of backend Forge tests are implemented in `tests/` directory and run
as a flake checks:

- `tests-eval` checks app configuration without building any app: assertions
  for wrong recipes, option types, computed values and flake outputs
  (`tests/eval.nix`). It runs in seconds.
- `tests-features` runs a test app which uses all features of services
  (`tests/fixtures/features/recipe.nix`) in container and NixOS runtimes.
- `tests-deployment` deploys the same app with its NixOS module, as on a real
  server (`tests/deployment.nix`).

To run tests, enter a project development environment first:

```bash
nix develop
```

Then, run all tests:

```bash
test-backend
```

Run only selected type of tests:

```bash
test-backend eval
test-backend features deployment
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
