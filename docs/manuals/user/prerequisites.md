# Prerequisites

NGI Forge runs on Linux and requires the following tools to be installed.
On Windows, use [WSL](#windows-wsl).

## Nix

The most important requirement of NGI Forge is [Nix](https://nixos.org/).
We recommend using the new [Nix CLI and Flakes](https://nix.dev/concepts/flakes).
For traditional Nix setup without Flakes, see the [traditional-nix](traditional-nix.md) section.

### Install Nix with Flakes included

1. Install Nix with new CLI and Flakes enabled:

```bash
curl -sSfL https://artifacts.nixos.org/nix-installer | sh -s -- install --enable-flakes
```

2. Accept binaries pre-built by NGI Forge (optional, highly recommended):

```bash
export NIX_CONFIG="accept-flake-config = true"
```

### Uninstall

Run the following command to uninstall Nix:

```bash
/nix/nix-installer uninstall
```

## Podman

[Podman](https://podman.io/) and [podman-compose](https://github.com/containers/podman-compose)
are required for running applications in containers. Install them using your
system package manager, for example on Fedora/RHEL:

```bash
sudo dnf install podman podman-compose
```

On Debian/Ubuntu:

```bash
sudo apt install podman podman-compose
```

On NixOS, follow the [Podman setup instructions on the NixOS Wiki](https://wiki.nixos.org/wiki/Podman).

## KVM

Running applications in a NixOS VM requires
[KVM](https://linux-kvm.org/page/Main_Page). This needs:

- A CPU with hardware virtualization support (Intel VT-x or AMD-V)
- KVM kernel modules loaded (`kvm_intel` or `kvm_amd`)
- User access to `/dev/kvm`

Verify KVM is available:

```bash
lsmod | grep kvm
```

If the kvm module is missing, enable virtualization in your BIOS/UEFI settings and
ensure the KVM kernel modules are loaded:

```bash
sudo modprobe kvm_intel   # Intel CPUs
sudo modprobe kvm_amd     # AMD CPUs
```

## Windows (WSL)

On Windows 10 (build 19041 or later) and Windows 11, run NGI Forge applications
in [NixOS-WSL](https://github.com/nix-community/NixOS-WSL), a NixOS distribution
for the [Windows Subsystem for Linux](https://learn.microsoft.com/en-us/windows/wsl/).
[WSLg](https://github.com/microsoft/wslg) shows GUI programs as Windows windows.
The CPU must support hardware virtualization and it must be enabled in the
BIOS/UEFI settings.

1. Install WSL in PowerShell as administrator, then restart Windows:

```powershell
wsl --install --no-distribution
```

2. Download `nixos.wsl` from the
   [latest NixOS-WSL release](https://github.com/nix-community/NixOS-WSL/releases/latest)
   and double-click it to install it, or run:

```powershell
wsl --install --from-file nixos.wsl
```

3. Open NixOS:

```powershell
wsl -d NixOS
```

4. Add these settings to `/etc/nixos/configuration.nix`:

```nix
nix.settings = {
  experimental-features = [ "nix-command" "flakes" ];
  accept-flake-config = true;
};
hardware.graphics.enable = true;
wsl.useWindowsDriver = true;
```

5. Apply the settings:

```bash
sudo nixos-rebuild switch
```

Run the **Program** and **Shell** commands in the NixOS shell. For the
**Container** runtime, also follow the [Podman](#podman) instructions for NixOS.
The **NixOS VM** runtime is not supported in WSL.
