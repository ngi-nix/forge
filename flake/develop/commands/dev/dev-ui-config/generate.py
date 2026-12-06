import sys
import subprocess
import shutil
import tempfile
from pathlib import Path
from faker import Faker

fake = Faker()


def run_command(cmd, **kwargs):
    print(f"\n+ {' '.join(map(str, cmd))}")
    return subprocess.run(cmd, **kwargs)


def generate_grants():
    grants = {"Commons": [], "Core": [], "Entrust": [], "Review": []}
    for _ in range(fake.random_int(min=1, max=3)):
        grants[fake.random_element(elements=list(grants.keys()))].append(fake.word())
    return grants


def generate_pkg_recipe(name, index, is_test_pkg=False):
    description = fake.sentence()
    return f"""{{
  config,
  lib,
  pkgs,
  ...
}}:
{{
pkgs."{name}" = {{
  version = "0.0.{index}";
  description = "{description}";
  homePage = "{fake.url()}";
  mainProgram = "{name}";
  license = lib.licenses.mit;

  source.url = "https://example.com/{name}.tar.gz";
  source.hash = lib.fakeHash;

  build.builders.standard.enable = true;
}};
}}
"""


def generate_app_recipe(name, index, is_test_app=False):
    grants = generate_grants()

    grant_lines = []
    for cat, items in grants.items():
        if items:
            vals = " ".join(f'"{v}"' for v in items)
            grant_lines.append(f"    {cat} = [ {vals} ];")

    grants_nix = "{\n" + "\n".join(grant_lines) + "\n  }"

    if is_test_app:
        cats = "[ Office ]"
    elif index == 0:
        cats = "[ Security ]"
    elif index == 1:
        cats = "[ Science ]"
    else:
        rand_cat = fake.random_element(
            elements=("Office", "Security", "Science", "System")
        )
        cats = f"[ {rand_cat} ]"

    # Force enable all runtimes for the test app
    program_en = "true" if is_test_app else str(fake.boolean()).lower()
    shell_en = "true" if is_test_app else str(fake.boolean()).lower()
    container_en = "true" if is_test_app else str(fake.boolean()).lower()
    nixos_vm_en = "true" if is_test_app else str(fake.boolean()).lower()
    # Mock mode builds no screenshot images, so the file can be empty.
    screenshots = (
        "  screenshots = [\n"
        '    { file = pkgs.emptyFile; caption = "Mock screenshot."; }\n'
        '    { file = pkgs.emptyFile; caption = "Second mock screenshot."; }\n'
        "  ];"
        if is_test_app
        else ""
    )

    return f"""{{
  config,
  forge-lib,
  lib,
  pkgs,
  ...
}}:
{{
apps."{name}" = {{
  description = "{fake.sentence()}";
  usage = "{fake.text()}\n\n[project documentation](https://example.com)\n\n[enter the Nix shell](app/mock-test#run-shell)";

  links = {{
    website = "{fake.url()}";
    docs = "{fake.url()}";
    source = "{fake.url()}";
  }};

  ngi.grants = {grants_nix};
  categories = with forge-lib.categories; {cats};

{screenshots}

  parameters.GREETING = {{
    description = "Text to print.";
    environment = "GREETING";
    value = "Hello World";
  }};
  parameters.LOG_LEVEL = {{
    description = "Verbosity of the logs.";
    environment = "LOG_LEVEL";
    enum = [ "info" "debug" "verbose" ];
    value = "info";
  }};

  services = {{
    components.{name} = {{
      process.commandModule.modules = [
        ({{ config, lib, ... }}: {{
          imports = [
            (lib.modules.importApply ../../../forge/upstream/lib/modules/generic/command-line.nix {{
              prefix = [ "portable" ];
            }})
          ];
          options.traditional = lib.mkOption {{
            type = lib.types.bool;
            default = false;
            description = "Print the greeting in the traditional format.";
          }};
          config.portable = {{
            executable = lib.getExe pkgs.hello;
            flagFormat = flag: {{
              option = "--${{flag}}";
              explicitBool = false;
              sep = null;
            }};
            flags.traditional = config.traditional;
          }};
        }})
      ];
      process.usageSpec = {{
        name = "hello";
        bin = "hello";
        cmd = {{
          name = "hello";
          flags = [
            {{
              name = "traditional";
              long = [ "traditional" ];
              short = [ "t" ];
              help = "Print the greeting in the traditional format.";
            }}
          ];
        }};
      }};
      process.configData.greeting = {{
        text = "Hello";
        path = "greeting";
      }};
      process.configModule = {{
        inputs = {{
          name = "{name}";
          modules = [
            ({{ config, lib, ... }}: {{
              options.settings = lib.mkOption {{
                type = lib.types.submodule {{
                  options = lib.genAttrs [ "first" "second" "third" "fourth" ] (field: lib.mkOption {{
                    type = lib.types.str;
                    default = field;
                    description = "The ${{field}} word.";
                  }}) // {{
                    server.port = lib.mkOption {{
                      type = lib.types.port;
                      default = 8080;
                      description = "Port of the server.";
                    }};
                  }};
                }};
                default = {{ }};
              }};
              config.portable.files."words.toml".source = (pkgs.formats.toml {{ }}).generate "words.toml" config.settings;
            }})
          ];
        }};
        settings."words.toml" = [ "settings" ];
      }};
    }};
    runtimes = {{
      container = {{
        enable = {container_en};
        components.{name}.packages = [ pkgs.hello ];
      }};
      nixos = {{
        enable = {nixos_vm_en};
        nixosConfig = {{ }};
      }};
    }};
  }};

  programs = {{
    packages = [ pkgs.hello ];
    runtimes.shell.enable = {shell_en};
    {"mainPackage = pkgs.hello;" if program_en == "true" else ""}
    runtimes.program.enable = {program_en};
  }};
}};
}}
"""


def main():
    try:
        num_apps = int(sys.argv[1]) if len(sys.argv) > 1 else 20
        num_pkgs = int(sys.argv[2]) if len(sys.argv) > 2 else 20
        out_path = Path(
            sys.argv[3] if len(sys.argv) > 3 else "ui/build/forge-config.json"
        )
    except (ValueError, IndexError):
        print("Usage: dev-ui-config <num_apps> <num_pkgs> <out_path>")
        sys.exit(1)

    git_root = Path(
        run_command(
            ["git", "rev-parse", "--show-toplevel"],
            stdout=subprocess.PIPE,
            text=True,
            check=True,
        ).stdout.strip()
    )
    if not out_path.is_absolute():
        out_path = git_root / out_path

    print(f"Generating {num_apps} apps and {num_pkgs} pkgs recipes...")

    with tempfile.TemporaryDirectory() as temp_dir:
        temp_path = Path(temp_dir)
        _ = shutil.copytree(
            git_root,
            temp_dir,
            dirs_exist_ok=True,
            ignore=shutil.ignore_patterns(".git"),
        )

        mock_recipes_root = temp_path / "recipes"
        if mock_recipes_root.exists():
            shutil.rmtree(mock_recipes_root)

        apps_dir, pkgs_dir = mock_recipes_root / "apps", mock_recipes_root / "pkgs"
        _ = apps_dir.mkdir(parents=True), pkgs_dir.mkdir(parents=True)

        # Generate an unchanging test app
        test_app_name = "mock-test"
        (apps_dir / test_app_name).mkdir(parents=True)
        with open(apps_dir / test_app_name / "recipe.nix", "w") as f:
            _ = f.write(generate_app_recipe(test_app_name, 0, is_test_app=True))

        for i in range(num_apps):
            app_name = f"mock-{i}"
            (apps_dir / app_name).mkdir(parents=True)
            with open(apps_dir / app_name / "recipe.nix", "w") as f:
                f.write(generate_app_recipe(app_name, i))

        # Generate a unchanging test package
        test_pkg_name = "mock-test-pkg"
        (pkgs_dir / test_pkg_name).mkdir(parents=True)
        with open(pkgs_dir / test_pkg_name / "recipe.nix", "w") as f:
            f.write(generate_pkg_recipe(test_pkg_name, 0, is_test_pkg=True))

        for i in range(num_pkgs):
            pkg_name = f"mock-pkg-{i}"
            (pkgs_dir / pkg_name).mkdir(parents=True)
            with open(pkgs_dir / pkg_name / "recipe.nix", "w") as f:
                f.write(generate_pkg_recipe(pkg_name, i))

        run_command(["git", "init"], cwd=str(temp_path), check=True)
        run_command(
            ["git", "config", "user.email", "foo@example.com"],
            cwd=str(temp_path),
            check=True,
        )
        run_command(
            ["git", "config", "user.name", "foo"],
            cwd=str(temp_path),
            check=True,
        )
        run_command(["git", "add", "."], cwd=str(temp_path), check=True)
        run_command(
            ["git", "commit", "-m", "gen mock recipes"],
            cwd=str(temp_path),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
        )

        try:
            result = run_command(
                ["nix", "eval", ".#_forge.config.text", "--raw"],
                cwd=str(temp_path),
                stdout=subprocess.PIPE,
                text=True,
                check=True,
            )
            config_text = result.stdout
        except subprocess.CalledProcessError:
            print("Nix evaluation failed in temp repo")
            sys.exit(1)

    tmp_dir = git_root / "ui/build/.tmp"
    tmp_dir.mkdir(parents=True, exist_ok=True)
    real_file = tmp_dir / "dev-ui-config.json"
    with open(real_file, "w") as f:
        f.write(config_text)

    if out_path.exists() or out_path.is_symlink():
        out_path.unlink()

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.symlink_to(real_file.relative_to(out_path.parent))
    print(f"Mock config symlinked: {out_path} -> {real_file}")

    sys.path.append("@forgeUIDir@")
    try:
        from build_app_resources import populate_resources_dir

        populate_resources_dir()
    except ImportError:
        pass


if __name__ == "__main__":
    main()
