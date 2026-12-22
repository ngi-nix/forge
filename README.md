# NGI Forge

[![nixbot](https://nixbot.ngi.nixos.org/badge/fa35225d-6fe4-49c4-82f4-85e6d48b0921.svg)](https://nixbot.ngi.nixos.org/repos/github/ngi-nix/forge) [![Nixpkgs build status](https://github.com/ngi-nix/forge/actions/workflows/nixpkgs-build-status.yml/badge.svg)](https://github.com/ngi-nix/forge/actions/workflows/nixpkgs-build-status.yml)

Forge is a platform for building source code (written by a human or LLM) to a
human reviewable, auditable and safely deployed app.

> [!WARNING]
> This software is in active development. Expect backwards incompatible changes.

## Features

- Intuitive configuration recipes for **packages** and multi-component
  **applications** using [module system](https://nix.dev/tutorials/module-system/index.html)

- Program, Shell, NixOS, and Container runtimes for applications

- [Application catalog](https://ngi.nixos.org) with trial and deployment
  instructions

```mermaid
graph LR
    subgraph PackageRecipe["1. Package recipe"]
        SRC[Source code]
        BUILD[Build instructions]
        PKG[Package]
    end

    subgraph AppRecipe["2. Application recipe"]
        RES[Resources]
        PKGS[Packages]
        CONF[Configuration]
        subgraph App["Application"]
            subgraph Features[" "]
                direction TB
                TLS[TLS]
                AUTH[Authentication]
                BACKUP[Backup and restore]
                MONITORING[Monitoring]
                TLS ~~~ AUTH ~~~ BACKUP ~~~ MONITORING
            end
            style Features fill:none,stroke:none
        end
    end

    subgraph Runtimes["3. Runtime environments"]
        PROGRAM["Program<br/>(CLI, GUI)"]
        SHELL["Shell<br/>(CLI)"]
        CONTAINER["Container<br/>(services)"]
        NIXOS["NixOS<br/>(services)"]
    end

    subgraph Deployment["4. Deployment"]
        DESKTOP[Desktop or server machine]
        BAREMETAL[NixOS bare metal]
        HETZNER[NixOS Hetzner]
        CLUSTER[Container cluster]
    end

    %% No background colors of numbered boxes.
    style PackageRecipe fill:none
    style AppRecipe fill:none
    style Runtimes fill:none
    style Deployment fill:none

    SRC & BUILD --> PKG
    PKG --> PKGS
    RES & PKGS & CONF --> App
    App --> PROGRAM & SHELL & CONTAINER & NIXOS
    PROGRAM & SHELL --> DESKTOP
    NIXOS --> BAREMETAL & HETZNER
    CONTAINER --> CLUSTER

    %% Invisible link, to align package recipe with application recipe.
    PKG ~~~ RES
```

## Development

Launch local development environment

```bash
nix develop
```

and choose a command from the menu e.g. `forge-ui`.

> [!NOTE]
> To save on download bandwidth and disk size, we support different types of shells depending on the required task:
>
> - `minimal`: only required tools
> - `ui`: minimal with local UI development tools
> - `ci`: minimal with CI/CD tools and checks
> - `default`: all tools
>
> To activate one of those shells, run:
>
> ```bash
> nix develop .#devShells.<system>.<shell-name>
> ```

## Self Hosting

- Initiate new Nix Forge instance from template

```bash
nix flake init --template github:ngi-nix/forge#provider
```

and follow instructions.

## Nixpkgs Repository

We package and maintain some NGI software in
[Nixpkgs](https://github.com/NixOS/nixpkgs) and re-use it in the Forge
application recipes.

Get a list of packages maintained in Nixpkgs

```bash
nix eval --json -f flake/develop/commands/maintenance/nixpkgs/list-nixpkgs.nix packages
```

## Credits

- This software was originally started as a fork of
  [imincik/nix-forge](https://github.com/imincik/nix-forge).

- Application hexagonal icons are adapted from the
  [NLnet Hex Gallery](https://nlnet.nl/gallery/hex.html), designed
  by the [NLnet Foundation](https://nlnet.nl/) and
  [Gust (@hex@lnrs.org)](https://social.lnrs.org/@hex) for NGI Zero-funded projects.
  Individual project logos and trademarks remain the property of their respective upstream projects.
