# Deployment

NGI Forge applications can be deployed to a physical or virtual machine as a
complete [NixOS](https://nixos.org/) system. The deployment consists of three
steps:

1. Create a NixOS system configuration that contains the application.
1. Describe disk partitioning with [disko](https://github.com/nix-community/disko).
1. Install the system on a remote machine with
   [nixos-anywhere](https://github.com/nix-community/nixos-anywhere).

To get started, pick an application which supports the `nixos` or `container`
runtimes from the [NGI Forge web UI](https://ngi.nixos.org) and click the
**Deploy** button in the top right.

```{note}
Deployment requires [Nix with Flakes](prerequisites.md#install-nix-with-flakes-included).
```

## Configuration

The deployment configuration is a [Nix Flake](https://nix.dev/concepts/flakes)
stored in a `flake.nix` file. It uses NGI Forge as an
input and defines:

- **NixOS system configuration** (`flake.nixosConfigurations.<app-name>`) -
  the operating system of the target machine, consisting of a list of NixOS
  modules: disk partitioning, boot loader, remote access and the application
  module.
- **Application configuration** (`perSystem.forge.apps.<app-name>`) - custom
  configuration of the application, including its parameters.
- **User access configuration** (`users.users.root.openssh.authorizedKeys.keys`) -
  public SSH key used to log in to the deployed machine. The
  `deploy.sshKeyCheck` module from NGI Forge fails the build if no user has
  an SSH key set.
- **Deployment environment** (`perSystem.devShells.default`) - tools needed
  for the deployment.

### Disk partitioning

[disko](https://github.com/nix-community/disko) describes disk partitioning,
formatting and mounting declaratively as a part of the NixOS configuration.

The deployment configuration uses the `deploy.defaultDiskoConfig` function
from NGI Forge, which creates a GPT partition table on the `device` disk with
three partitions and support to boot on both legacy BIOS and UEFI machines.

```nix
modules = [
  inputs.disko.nixosModules.disko
  (inputs.forge.lib.deploy.defaultDiskoConfig { device = "/dev/sda"; })
  ...
];
```

| Partition | Size            | Purpose                                                               |
| --------- | --------------- | --------------------------------------------------------------------- |
| `boot`    | 1 MB            | BIOS boot partition (`EF02`) used by GRUB on legacy BIOS systems      |
| `ESP`     | 512 MB          | EFI system partition (`EF00`) formatted as `vfat`, mounted to `/boot` |
| `root`    | remaining space | root filesystem formatted as `ext4`, mounted to `/`                   |

For a custom layout, replace the function with your own disko configuration.
The function is equivalent to:

```nix
disko.devices.disk.main = {
  type = "disk";
  device = "/dev/sda";
  content = {
    type = "gpt";
    partitions = {
      boot = {
        size = "1M";
        type = "EF02";
      };
      ESP = {
        size = "512M";
        type = "EF00";
        content = {
          type = "filesystem";
          format = "vfat";
          mountpoint = "/boot";
          mountOptions = [ "umask=0077" ];
        };
      };
      root = {
        size = "100%";
        content = {
          type = "filesystem";
          format = "ext4";
          mountpoint = "/";
        };
      };
    };
  };
};
```

The boot loader configuration matching this layout is in the
`deploy.defaultBootLoaderConfig` module from NGI Forge:

```nix
modules = [
  inputs.forge.lib.deploy.defaultBootLoaderConfig
  ...
];
```

It is equivalent to:

```nix
boot.loader.grub = {
  efiSupport = true;
  efiInstallAsRemovable = true;
};
```

```{warning}
Don't forget to match the main device to the disk of the target machine, where
you want to deploy. To list the available disks, run `lsblk` and choose the
appropriate one (e.g. `/dev/sda`, `/dev/vda` or `/dev/nvme0n1`).
```

See the [disko examples](https://github.com/nix-community/disko/tree/master/example)
for other layouts, such as LVM, LUKS encryption, RAID or ZFS.

### Application parameters

If the application has parameters, for example its port, the application
configuration lists them with their default values. Change a value to customize
the deployed application:

```nix
forge.apps.my-app = {
  enable = true;

  # Port of the web interface.
  parameters.port.value = lib.mkForce 9090;
};
```

The application recipe sets the default values too, hence `lib.mkForce`.

Runtime parameters (with `runtime = true` in the application recipe) can also be
changed on the deployed system, without a rebuild. Set them as
`FORGE_PARAMETER_<NAME>` variables (eg. `FORGE_PARAMETER_DB_NAME` for the
`dbName` parameter) in the `/etc/forge/<app-name>/parameters.env` file, and
restart the services of the application (named after its components). The file
is created on boot with the runtime parameters and their default values
commented out, and it is kept after rebuilds:

```bash
sudo sed -i 's/^# FORGE_PARAMETER_DB_NAME=.*/FORGE_PARAMETER_DB_NAME=example/' /etc/forge/my-app/parameters.env
sudo systemctl restart my-service
```

### Reverse proxy

If reverse proxy is used in the application, set domain name and accept the
[Let's Encrypt terms](https://letsencrypt.org/repository/). A Let's Encrypt
certificate is ordered for the domain on first boot, and renewed automatically.

These options are set in the NixOS system configuration module
(`flake.nixosConfigurations.<app-name>`), not in the application configuration
(`perSystem.forge.apps.<app-name>`):

```nix
{
  forge.apps.my-app.reverseProxy.domain = "my-app.example.org";

  security.acme.acceptTerms = true;
  # Optional email for certificate expiration notices
  security.acme.defaults.email = "admin@example.org";
}
```

Before deployment, create a DNS record of domain pointing to the IP address of
a target machine! Proxy listens on ports 80 (HTTP, redirects to HTTPS) and 443
(HTTPS), which must be reachable from Internet. Until the certificate is issued,
the proxy uses a self-signed certificate as fallback.

### Test configuration

Evaluate the configuration to quickly check it for errors:

```bash
nix eval .#nixosConfigurations.my-app.config.system.build.toplevel
```

Then test the configuration in a local virtual machine:

```bash
nix run .#nixosConfigurations.my-app.config.system.build.vm
```

### Deployment environment

The deployment configuration also defines a development shell
(`perSystem.devShells.default`) containing all tools needed for the
deployment:

- [nixos-anywhere](https://github.com/nix-community/nixos-anywhere) - installs
  NixOS on the target machine
- [nixos-rebuild](https://nixos.org/manual/nixos/stable/#sec-changing-config) -
  updates the deployed system
- [hcloud](https://github.com/hetznercloud/cli) - manages Hetzner Cloud servers
  (Hetzner Cloud deployment only)

Launch the deployment environment in the directory containing `flake.nix`:

```bash
nix develop
```

All commands in the following sections are expected to run in this
environment.

## Deployment

### Bare metal preparation

1. Download the NixOS **Minimal ISO image** for your machine architecture from
   the [NixOS download page](https://nixos.org/download/#nixos-iso).

2. Write the image to a USB flash drive (replace `/dev/sdX` with the USB drive
   device, all data on it will be erased):

```bash
sudo dd if=nixos-minimal-<version>-x86_64-linux.iso of=/dev/sdX bs=4M status=progress conv=fsync
```

3. Boot the target machine from the USB flash drive.

4. In the installer console, set a password for the `root` user to enable
   SSH login and find out the machine IP address:

```bash
sudo passwd root
ip address
```

### Hetzner Cloud preparation

1. Create an API token in the [Hetzner Cloud Console](https://console.hetzner.cloud/)
   and upload your public SSH key.

2. Create a server running Ubuntu:

```bash
export HCLOUD_TOKEN=<api-token>

hcloud server create \
  --name my-app \
  --type <server-type> \
  --image ubuntu-24.04 \
  --ssh-key <ssh-key-name>
```

### Application secrets

In a deployed application, insecure default secret values from the recipe,
which are publicly known, are replaced with random secrets. They are generated
on the target machine on first boot, before application services start.
Services read them using systemd's `LoadCredential`.

Generated secrets are stored in
`/var/lib/forge/secrets/<app-name>/<component>/<secret>` files, readable only by
`root`. Print them, for example to get an admin password:

```bash
ssh root@<ip-address> grep -r . /var/lib/forge/secrets/my-app
```

Secrets are generated only once and kept after updates and restarts. To
generate a new secret, delete its file and restart services:

```bash
rm /var/lib/forge/secrets/my-app/my-service/secret-key
systemctl restart my-app-generate-secrets.service my-service.service
```

```{warning}
Generated secrets exist only on the target machine. For production, manage
application secrets with a secrets management tool, as described below.
```

#### Manage secrets with a secrets management tool

Use a secrets management tool, such as
[agenix](https://github.com/ryantm/agenix) or
[sops-nix](https://github.com/Mic92/sops-nix). Both tools store secrets
encrypted next to `flake.nix`, so they can be committed to git, and decrypt them
on the target machine. Secrets managed this way are not generated.

Secrets are encrypted for the SSH host key of the deployed machine. Retrieve
its public key:

```bash
ssh-keyscan -t ed25519 <ip-address>
```

```{important}
The deployed application already uses generated secrets. Some applications keep
a secret in their data, for example an admin password set on first start, or a
key which encrypts stored data. When creating a secret in the secrets management
tool, enter its current generated value (see above how to print it), unless you
want to change it. A new value can lock you out of the application or make its
data unreadable. A new value must also keep the secret format stated in its
description, for example `admin:<password>` for Stalwart.
```

After the secrets management tool provides all application secrets, generated
secrets are not used anymore. Delete them from
`/var/lib/forge/secrets/<app-name>/`.

##### agenix

1. Add the agenix input and its NixOS module to `flake.nix`:

   ```nix
   inputs.agenix.url = "github:ryantm/agenix";
   inputs.agenix.inputs.nixpkgs.follows = "forge/nixpkgs";
   ```

   ```nix
   modules = [
     inputs.agenix.nixosModules.default
     ...
   ];
   ```

2. In an `agenix-rules.nix` file, list public keys which can decrypt each secret:
   the SSH host key of the deployed machine (retrieved with `ssh-keyscan`), and
   your own SSH key to be able to edit the secret later:

   ```nix
   {
     "my-app-secret-key.age".publicKeys = [
       "ssh-ed25519 AAAA... root@my-app"
       "ssh-ed25519 AAAA... user@host"
     ];
   }
   ```

3. Next to `agenix-rules.nix`, create the encrypted secret file and add both
   files to git. The command opens an editor, where you enter the secret value
   (current generated value, see above):

   ```bash
   nix run github:ryantm/agenix -- -e my-app-secret-key.age
   git add agenix-rules.nix my-app-secret-key.age
   ```

4. Add a secrets module to the `modules` list in `flake.nix`. It declares the
   encrypted secret file and sets the application secret to the decrypted secret
   path (`config` gives access to it):

   ```nix
   modules = [
     ...

     # Application secrets
     (
       { config, ... }:
       {
         age.secrets.my-app-secret-key.file = ./my-app-secret-key.age;

         forge.apps.my-app.secrets.my-service.secret-key = config.age.secrets.my-app-secret-key.path;
       }
     )
   ];
   ```

The deployment directory then contains:

```text
.
├── flake.nix
├── agenix-rules.nix
└── my-app-secret-key.age    # encrypted secret
```

and agenix configuration is in these parts of `flake.nix`:

```nix
# flake.nix
{
  inputs.agenix.url = "github:ryantm/agenix";
  inputs.agenix.inputs.nixpkgs.follows = "forge/nixpkgs";
  ...

  outputs =
    inputs@{ self, ... }:
    inputs.forge.inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      ...

      # NixOS system configuration
      flake.nixosConfigurations.my-app = inputs.forge.inputs.nixpkgs.lib.nixosSystem {
        ...
        modules = [
          ...

          # Application module
          self.packages.x86_64-linux.apps.my-app.nixosModules.default

          # Secrets management
          inputs.agenix.nixosModules.default

          # Application secrets
          (
            { config, ... }:
            {
              age.secrets.my-app-secret-key.file = ./my-app-secret-key.age;

              forge.apps.my-app.secrets.my-service.secret-key = config.age.secrets.my-app-secret-key.path;
            }
          )
        ];
      };

      ...
    };
}
```

##### sops-nix

1. Add the sops-nix input and its NixOS module to `flake.nix`:

   ```nix
   inputs.sops-nix.url = "github:Mic92/sops-nix";
   inputs.sops-nix.inputs.nixpkgs.follows = "forge/nixpkgs";
   ```

   ```nix
   modules = [
     inputs.sops-nix.nixosModules.sops
     ...
   ];
   ```

2. sops-nix uses age keys. Retrieve the SSH host key of the deployed machine,
   and convert it to an age key:

   ```bash
   ssh-keyscan -t ed25519 <ip-address> | nix run nixpkgs#ssh-to-age
   ```

   To be able to edit the secrets later, create your own age key, and print its
   public key:

   ```bash
   mkdir -p ~/.config/sops/age
   nix shell nixpkgs#age --command age-keygen -o ~/.config/sops/age/keys.txt
   nix shell nixpkgs#age --command age-keygen -y ~/.config/sops/age/keys.txt
   ```

3. In a `.sops.yaml` file, list age keys which can decrypt the secrets: the
   target machine key and your own key:

   ```yaml
   creation_rules:
     - path_regex: secrets\.yaml$
       age: age1...,age1...
   ```

4. Create the encrypted `secrets.yaml` file and add both files to git. The
   command opens an editor with a YAML file, where you add the secret with its
   current generated value, see above (e.g. `my-service: { secret-key: <value> }`):

   ```bash
   nix run nixpkgs#sops -- secrets.yaml
   git add .sops.yaml secrets.yaml
   ```

5. Add a secrets module to the `modules` list in `flake.nix`. It declares the
   encrypted secrets file and the secret, and sets the application secret to the
   decrypted secret path (`config` gives access to it):

   ```nix
   modules = [
     ...

     # Application secrets
     (
       { config, ... }:
       {
         sops.defaultSopsFile = ./secrets.yaml;
         sops.secrets."my-service/secret-key" = { };

         forge.apps.my-app.secrets.my-service.secret-key = config.sops.secrets."my-service/secret-key".path;
       }
     )
   ];
   ```

The deployment directory then contains:

```text
.
├── flake.nix
├── .sops.yaml
└── secrets.yaml             # encrypted secrets
```

and sops-nix configuration is in these parts of `flake.nix`:

```nix
# flake.nix
{
  inputs.sops-nix.url = "github:Mic92/sops-nix";
  inputs.sops-nix.inputs.nixpkgs.follows = "forge/nixpkgs";
  ...

  outputs =
    inputs@{ self, ... }:
    inputs.forge.inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      ...

      # NixOS system configuration
      flake.nixosConfigurations.my-app = inputs.forge.inputs.nixpkgs.lib.nixosSystem {
        ...
        modules = [
          ...

          # Application module
          self.packages.x86_64-linux.apps.my-app.nixosModules.default

          # Secrets management
          inputs.sops-nix.nixosModules.sops

          # Application secrets
          (
            { config, ... }:
            {
              sops.defaultSopsFile = ./secrets.yaml;
              sops.secrets."my-service/secret-key" = { };

              forge.apps.my-app.secrets.my-service.secret-key = config.sops.secrets."my-service/secret-key".path;
            }
          )
        ];
      };

      ...
    };
}
```

#### Containers

Containers (`nix run .#apps.my-app.container`) and the application NixOS VM
(`nix run .#apps.my-app.vm`) are meant for trying out the application, so they
use insecure default secret values. Only NixOS deployments generate secrets by
default.

To generate container secrets instead, set its `CREDENTIALS_DIRECTORY`
environment variable to `/var/lib/forge/secrets/<app-name>/<component>` in a
compose file passed in the `COMPOSE_OVERRIDE_FILE` environment variable. Secrets are
generated on first container start, in the same location as in a NixOS
deployment, and kept in the `<component>-secrets` volume. To use a
secret managed by a secrets management tool, also mount its file over the
generated secret:

```yaml
# compose-override.yaml
services:
  my-service:
    environment:
      CREDENTIALS_DIRECTORY: /var/lib/forge/secrets/my-app/my-service
    volumes:
      # Optional, a secret managed by a secrets management tool
      - /run/agenix/my-app-secret-key:/var/lib/forge/secrets/my-app/my-service/secret-key:ro
```

```bash
COMPOSE_OVERRIDE_FILE=compose-override.yaml nix run .#apps.my-app.container
```

Print a generated secret:

```bash
podman cp my-app_my-service_1:/var/lib/forge/secrets/my-app/my-service/secret-key - | tar -xO; echo
```

Runtime parameters (with `runtime = true` in the application recipe) can be
changed when the containers start, without a rebuild, with the
`FORGE_PARAMETER_<NAME>` environment variables:

```bash
FORGE_PARAMETER_DB_NAME=example nix run .#apps.my-app.container
```

To run the containers without compose, load the images into podman with the
`latest` tag, and see their runtime parameters in the image labels:

```bash
nix run .#apps.my-app.container.load
podman image inspect localhost/my-app-my-service:latest
```

The service user in the container must be able to read mounted secret files. With rootless podman, set a file owner or mode which allows it, or
run podman as `root`.

### NixOS deployment

1. Replace Ubuntu with NixOS by running the nixos-anywhere command above with
   the IP address of the created server.

[nixos-anywhere](https://github.com/nix-community/nixos-anywhere) installs
NixOS on a remote machine over SSH. The target machine must be running any
Linux system (for example Ubuntu) or a rescue system, and must be reachable as
`root` over SSH with your SSH key.

nixos-anywhere boots the target machine into a temporary NixOS installer
(using kexec), partitions and formats the disks with disko, installs the NixOS
system configuration and reboots into it.

```{warning}
All data on the target machine disk will be erased.
```

```bash
nixos-anywhere --flake .#my-app --target-host root@<ip-address>
```

After the deployment finishes, log in to the machine with:

```bash
ssh root@<ip-address>
```

## Update

To apply configuration changes to an already deployed machine, use
`nixos-rebuild` instead of reinstalling the system:

```bash
nixos-rebuild switch --flake .#my-app --target-host root@<ip-address>
```

## Security hardening

The default deployment configuration allows `root` user to log in over SSH,
which is convenient for the initial installation. For a machine exposed to the
internet, it is recommended to apply the following basic hardening steps.

### Create an administrator user

Instead of logging in as `root`, create a regular `admin` user with
administrator (`sudo`) privileges and your public SSH key. Add the following
configuration to the `System configuration` module in `flake.nix`:

```nix
users.users.admin = {
  isNormalUser = true;
  extraGroups = [ "wheel" ]; # allow to use sudo
  openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAA... user@host"
  ];
};

# Allow to use sudo without password (the user has no password set)
security.sudo.wheelNeedsPassword = false;

# Allow administrators to deploy system updates
nix.settings.trusted-users = [ "@wheel" ];
```

### Disable root login and password authentication

Allow SSH login only with SSH keys and only for regular users. Replace the
`users.users.root.openssh.authorizedKeys.keys` list in `flake.nix` with the
following configuration:

```nix
users.users.root.openssh.authorizedKeys.keys = [ ];

services.openssh.settings = {
  PermitRootLogin = "no";
  PasswordAuthentication = false;
  KbdInteractiveAuthentication = false;
};
```

### Block brute-force attacks

[fail2ban](https://github.com/fail2ban/fail2ban) monitors SSH login attempts
and temporarily bans IP addresses with too many failed attempts:

```nix
services.fail2ban.enable = true;
```

### Firewall

The firewall is enabled by default. Only the SSH port and the ports of the
application endpoints are open. The application module opens the endpoint ports
(`networking.firewall.allowedTCPPorts` and `allowedUDPPorts`), so they follow
the application parameters. Don't open any additional ports unless they are
required.

### Apply the changes

Apply the configuration changes as `root` user for the last time:

```bash
nixos-rebuild switch --flake .#my-app --target-host root@<ip-address>
```

```{warning}
Before closing the current SSH session, verify that you can log in as the
`admin` user (`ssh admin@<ip-address>`), otherwise you may lose access to the
machine.
```

From now on, log in and deploy updates as the `admin` user:

```bash
ssh admin@<ip-address>

nixos-rebuild switch --flake .#my-app --target-host admin@<ip-address> --sudo
```
