"""forge-update: Update forge package recipes to latest upstream versions."""

import argparse
import os
import subprocess
import sys
from collections.abc import Generator
from contextlib import contextmanager
from dataclasses import dataclass, field
from pathlib import Path

from colorama import Fore, Style
from colorama import init as colorama_init

from .builder import NixBuildHashUpdater
from .errors import CommitError, ForgeUpdateError
from .interfaces import HashUpdaterProtocol, VersionDetectorProtocol
from .recipe import RecipeParser, RecipeWriter
from .types import PackageEntry, Recipe, VersionResult
from .version import GitVersionDetector

colorama_init()


def style(text: str, *parts: str) -> str:
    if not sys.stdout.isatty() or os.environ.get("NO_COLOR"):
        return text
    return "".join(parts) + text + Style.RESET_ALL


def _print_changes(writer: RecipeWriter, before: int) -> None:
    for field, old, new in writer.pending_changes[before:]:
        print(f"  {style(field, Style.BRIGHT)}")
        print(f"    {style(f'-{old}', Fore.RED)}")
        print(f"    {style(f'+{new}', Fore.GREEN)}")


@contextmanager
def _progress(label: str) -> Generator[None]:
    print(f"  {style(label, Style.BRIGHT)} (in progress)", end="\r", flush=True)
    try:
        yield
    finally:
        _ = sys.stdout.write("\r\033[K")


def _stderr_text(exc: subprocess.CalledProcessError) -> str:
    stderr = exc.stderr or ""
    # Git runs without text=True, so stderr is bytes. Decode undecodable
    # sequences instead of raising; pass through a str if text mode is added.
    return stderr.decode(errors="replace") if isinstance(stderr, bytes) else stderr


def _run_git(args: list[str], pname: str) -> None:
    try:
        _ = subprocess.run(args, check=True, capture_output=True)
    except subprocess.CalledProcessError as e:
        raise CommitError(
            pname, " ".join(args[:2]), e.returncode, _stderr_text(e)
        ) from e


def _commit_recipe(recipe: Recipe, pkg: PackageEntry, result: VersionResult) -> None:
    msg = f"recipes(pkgs.{pkg.pname}): {pkg.version} -> {result.version}"
    _run_git(["git", "add", str(recipe.abs_path)], pkg.pname)
    _run_git(["git", "commit", "-m", msg], pkg.pname)
    print(f"  {style('committed', Style.DIM)}")


@dataclass
class Args(argparse.Namespace):
    recipe: list[str] = field(default_factory=list)
    all: bool = False
    version: str | None = None
    dry_run: bool = False
    commit: bool = False
    skip_prefetch: bool = False
    prefetch_timeout: int = 180
    recipes_root: Path = Path("recipes/pkgs")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="forge-update",
        description="Update forge package recipes to latest upstream versions",
    )

    _ = parser.add_argument("recipe", nargs="*", metavar="RECIPE")
    _ = parser.add_argument(
        "--all",
        action="store_true",
        help="Update all recipes in `--recipes-root`",
    )
    _ = parser.add_argument("--version")
    _ = parser.add_argument("--dry-run", action="store_true")
    _ = parser.add_argument(
        "--commit",
        action=argparse.BooleanOptionalAction,
        help="Commit recipe changes to git (default: --no-commit)",
    )
    _ = parser.add_argument("--skip-prefetch", action="store_true")
    _ = parser.add_argument(
        "--prefetch-timeout",
        type=int,
        help="Timeout in seconds for the source hash fetching (default: 180)",
    )
    _ = parser.add_argument(
        "--recipes-root",
        type=Path,
        help="Path to the directory that contains recipe files to update (default: recipes/pkgs)",
    )

    return parser


def parse_args(argv: list[str] | None = None) -> Args:
    return build_parser().parse_args(argv, namespace=Args())


def main(
    argv: list[str] | None = None,
    *,
    detector: VersionDetectorProtocol | None = None,
    hash_updater: HashUpdaterProtocol | None = None,
) -> int:
    args = parse_args(argv)

    if not args.recipe and not args.all:
        build_parser().print_help()
        return 0

    if args.all and args.recipe:
        build_parser().error("--all cannot be used with recipe names")

    if detector is None:
        detector = GitVersionDetector()

    if hash_updater is None:
        hash_updater = NixBuildHashUpdater(
            dry_run=args.dry_run,
            source_timeout=args.prefetch_timeout,
        )

    names = (
        sorted(p.name for p in args.recipes_root.iterdir() if p.is_dir())
        if args.all
        else args.recipe
    )

    parser = RecipeParser(args.recipes_root)
    failed = False

    for i, name in enumerate(names):
        if i > 0:
            print()

        recipe: Recipe | None = None
        original_text: str | None = None
        writer = RecipeWriter(dry_run=args.dry_run)

        try:
            path = parser.get_recipe_file(name)
            recipe = parser.parse_recipe_file(path)
            pkg = recipe.packages[0]

            original_text = recipe.abs_path.read_text()

            if args.version:
                result = VersionResult(version=args.version, rev="")
            else:
                result = detector.detect(recipe)

            source_git = pkg.source.git
            rev_current = source_git.rev if source_git else ""
            rev_changed = (
                not result.self_ref and result.rev != "" and result.rev != rev_current
            )
            version_current = pkg.version
            version_new = result.version
            version_changed = version_current != version_new

            print(style(name, Fore.YELLOW + Style.BRIGHT))

            if not version_changed and not rev_changed:
                print(f"  {style('already at ' + version_current, Fore.YELLOW)}")
                continue

            writer.update_version(recipe, pkg.pname, version_new)
            _print_changes(writer, 0)

            if not result.self_ref and result.rev:
                before = len(writer.pending_changes)
                writer.update_git_rev(recipe, pkg.pname, result.rev)
                _print_changes(writer, before)

            should_update_hashes = (
                source_git is not None
                and result.rev
                and not args.dry_run
                and not args.skip_prefetch
            )
            if should_update_hashes:
                before = len(writer.pending_changes)
                with _progress("source.hash"):
                    hash_updater.update_source(recipe, writer, pkg)
                _print_changes(writer, before)

                field = hash_updater.field_name(pkg)
                if field:
                    before = len(writer.pending_changes)
                    with _progress(field):
                        hash_updater.update(recipe, writer, pkg)
                    _print_changes(writer, before)

            writer.apply_text(recipe)
            # The update is on disk. A later failure (for example a failed
            # commit) must not restore the pre-update bytes.
            original_text = None

            if args.commit and not args.dry_run:
                _commit_recipe(recipe, pkg, result)
        except ForgeUpdateError as e:
            if recipe and original_text:
                writer.apply_text(recipe, original_text)
            print(style(name, Fore.YELLOW + Style.BRIGHT))
            print(f"  {style(str(e), Fore.RED)}")
            failed = True
            continue

    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
