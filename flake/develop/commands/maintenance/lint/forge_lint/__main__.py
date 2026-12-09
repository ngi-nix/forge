"""forge-lint: check the style of application recipes.

For each application, check its recipe (`recipes/apps/<app>/recipe.nix`) with
the rules of the recipe style guide (attribute order, blank lines and nesting).
Print `<file>:<line>: <rule>: <message>` for each violation, with `--verbose`
followed by an example of the bad and the good style. Exit with status 1 if
there are any violations.
"""

import argparse
import subprocess
import sys
from pathlib import Path
from textwrap import indent

from .lint import lint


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

    count = 0
    failed_apps = 0
    apps = sorted(set(args.apps or recipes))
    for name in apps:
        recipe = recipes[name]
        violations = lint(recipe.read_bytes())
        for violation in violations:
            print(
                f"{recipe.relative_to(root)}:{violation.line}:"
                f" {violation.rule}: {violation.message}"
            )
            if args.verbose:
                for label, example in (
                    ("bad", violation.bad),
                    ("good", violation.good),
                ):
                    print(f"  {label}:")
                    print(indent(example, "    "))
                print()
        count += len(violations)
        failed_apps += bool(violations)
    if count:
        sys.exit(
            f"{count} violations in {failed_apps} of {len(apps)} checked applications"
        )
