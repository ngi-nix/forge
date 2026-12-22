# How to develop

Enter a development shell environment:

```bash
nix develop
```

Alternatively, use [`direnv`](https://direnv.net/) to automatically launch the
environment when entering Forge source code directory:

```bash
echo -e "watch_dir flake/develop/\nuse nix" >.envrc # or cp .envrc.example .envrc

direnv allow
```

Note that to save on download bandwidth and disk size, we support different types of shells depending on the required task:

- `minimal`: only required tools
- `ui`: minimal with local UI development tools
- `ci`: minimal with CI/CD tools and checks
- `default`: all tools

To activate one of those shells, run:

```bash
nix develop .#devShells.<system>.<shell-name>
```

## UI development

Launch development server with automatic rebuild on change:

```bash
dev-ui
```

Stop the services by pressing Ctrl-C.

You can supervise those services with:

```bash
systemctl --user status ngi_nix_dev-'*'.service
```

For convenience `systemd-manager-tui` is also provisioned by the development
shell to do the same.

### UI configuration file

Forge UI is configured using `forge-config.json`. Build it with:

```bash
nix build .#_forge.config
```

This file contains only configuration values listed in
`forge/lib/ui-config.nix`.

To use a new configuration value in UI:

1. Add it to `forge/lib/ui-config.nix`.
2. Add it to Elm decoder in `ui/src/Main/Config.elm` or `ui/src/Main/Config/`.
3. Run `nix build .#_forge.ui`. Build fails if decoders don't match the file.
