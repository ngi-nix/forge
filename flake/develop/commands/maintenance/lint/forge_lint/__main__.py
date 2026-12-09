"""forge-lint: check the style and the content of application recipes.

For each application, check its recipe (`recipes/apps/<app>/recipe.nix`) with
the rules of the recipe style guide (attribute order, blank lines, nesting and
hard-coded ports). With `--content`, also check the evaluated configuration of
the application (missing tests and metadata, endpoint ports which are not
parameters).

Print `<file>:<line>: <rule>: <message>` for each violation (without the line
for content checks), with `--verbose` followed by an example of the bad and the
good style. Exit with status 1 if there are any violations.
"""

import argparse
import json
import subprocess
import sys
from pathlib import Path
from textwrap import indent

from . import content
from .lint import Violation, lint


def eval_content(flake: str, names: list[str]) -> dict[str, dict]:
    """The data of the content checks of each application, by name."""
    result = subprocess.run(
        [
            "nix",
            "eval",
            "--json",
            f"{flake}#apps",
            "--apply",
            content.eval_expression(names),
        ],
        capture_output=True,
    )
    if result.returncode != 0:
        sys.exit(result.stderr.decode())
    return json.loads(result.stdout)


def print_violation(file: Path, violation: Violation, verbose: bool) -> None:
    location = file if violation.line is None else f"{file}:{violation.line}"
    print(f"{location}: {violation.rule}: {violation.message}")
    if verbose:
        for label, example in (("bad", violation.bad), ("good", violation.good)):
            print(f"  {label}:")
            print(indent(example, "    "))
        print()


def main() -> None:
    parser = argparse.ArgumentParser(
        prog="forge-lint", description=(__doc__ or "").split("\n")[0]
    )
    parser.add_argument(
        "apps",
        nargs="*",
        metavar="APP",
        help="applications to check",
    )
    parser.add_argument(
        "--all",
        action="store_true",
        help="check all applications",
    )
    parser.add_argument(
        "-c",
        "--content",
        action="store_true",
        help="also check the content of the applications (evaluated with Nix)",
    )
    parser.add_argument(
        "--flake",
        default=".",
        help="flake with the applications, for `--content` (default: %(default)s)",
    )
    parser.add_argument(
        "-v",
        "--verbose",
        action="store_true",
        help="print an example of the bad and the good style for each violation",
    )
    args = parser.parse_args()
    if not args.apps and not args.all:
        parser.print_help()
        sys.exit(0)
    if args.apps and args.all:
        parser.error("use either application names or `--all`")

    root = Path(
        subprocess.run(
            ["git", "rev-parse", "--show-toplevel"],
            capture_output=True,
            text=True,
            check=True,
        ).stdout.strip()
    )
    apps_dir = root / "recipes" / "apps"
    recipes = {path.parent.name: path for path in apps_dir.glob("*/recipe.nix")}

    unknown = [name for name in args.apps if name not in recipes]
    if unknown:
        sys.exit(f"unknown applications: {', '.join(unknown)}")

    apps = sorted(set(args.apps or recipes))
    content_data = eval_content(args.flake, apps) if args.content else {}

    count = 0
    failed_apps = 0
    for name in apps:
        recipe = recipes[name]
        violations = lint(recipe.read_bytes())
        if args.content:
            data = content_data.get(name)
            if data is None:
                print(
                    f"{name}: not an application of the flake, content not checked",
                    file=sys.stderr,
                )
            elif data.get("unfree"):
                print(
                    f"{name}: unfree application, content not checked", file=sys.stderr
                )
            else:
                violations += content.check(data)
        for violation in violations:
            print_violation(recipe.relative_to(root), violation, args.verbose)
        count += len(violations)
        failed_apps += bool(violations)
    if count:
        sys.exit(
            f"{count} violations in {failed_apps} of {len(apps)} checked applications"
        )
