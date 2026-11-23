import subprocess
from typing import Callable

from . import regexes
from .errors import BuildError
from .interfaces import HashUpdaterProtocol
from .recipe import RecipeWriter
from .types import BuilderType, PackageEntry, Recipe


class NixBuildHashUpdater(HashUpdaterProtocol):
    """Fetch recipe hashes by running ``nix build`` and reading the mismatch."""

    source_timeout: int

    def __init__(self, dry_run: bool = False, source_timeout: int = 180) -> None:
        self.dry_run = dry_run
        self.source_timeout = source_timeout

    def update_source(
        self, recipe: Recipe, writer: RecipeWriter, pkg: PackageEntry
    ) -> None:
        self._update_single(
            recipe,
            pkg.pname,
            writer,
            "source.hash",
            writer.update_source_hash,
            attr=f"pkgs.{pkg.pname}.src",
            timeout=self.source_timeout,
        )

    def field_name(self, pkg: PackageEntry) -> str | None:
        match pkg.builder_type:
            case BuilderType.GO:
                bh = pkg.builder_hashes
                if bh.vendor_hash is not None:
                    return "vendorHash"
                return None
            case BuilderType.RUST:
                return "cargoHash"
            case BuilderType.NPM:
                return "npmDepsHash"
            case BuilderType.PNPM:
                return "pnpmDepsHash"
            case _:
                return None

    def update(self, recipe: Recipe, writer: RecipeWriter, pkg: PackageEntry) -> None:
        # NOTE: Fetching ecosystem dependencies can take some long time,
        # so we don't want to time them out.
        match pkg.builder_type:
            case BuilderType.RUST:
                self._update_single(
                    recipe,
                    pkg.pname,
                    writer,
                    "cargoHash",
                    writer.update_cargo_hash,
                    attr=f"pkgs.{pkg.pname}",
                    timeout=None,
                )
            case BuilderType.GO:
                bh = pkg.builder_hashes
                if bh.vendor_hash is not None:
                    self._update_single(
                        recipe,
                        pkg.pname,
                        writer,
                        "vendorHash",
                        writer.update_vendor_hash,
                        attr=f"pkgs.{pkg.pname}",
                        timeout=None,
                    )
            case BuilderType.NPM:
                self._update_single(
                    recipe,
                    pkg.pname,
                    writer,
                    "npmDepsHash",
                    writer.update_npm_deps_hash,
                    attr=f"pkgs.{pkg.pname}",
                    timeout=None,
                )
            case BuilderType.PNPM:
                self._update_single(
                    recipe,
                    pkg.pname,
                    writer,
                    "pnpmDepsHash",
                    writer.update_pnpm_deps_hash,
                    attr=f"pkgs.{pkg.pname}",
                    timeout=None,
                )
            case _:
                return

    def _update_single(
        self,
        recipe: Recipe,
        pname: str,
        writer: RecipeWriter,
        field_name: str,
        updater: Callable[..., None],
        *,
        attr: str,
        timeout: int | None,
    ) -> None:
        if self.dry_run:
            return

        before = len(writer.pending_changes)
        original_text = recipe.abs_path.read_text()

        writer.apply_text(recipe)
        updater(recipe, pname, "")
        writer.apply_text(recipe)

        try:
            result = subprocess.run(
                ["nix", "build", f".#{attr}", "--no-link"],
                capture_output=True,
                text=True,
                timeout=timeout,
            )
        except subprocess.TimeoutExpired:
            raise BuildError(pname, -1, f"nix build timed out ({timeout}s)")
        finally:
            writer.apply_text(recipe, original_text)

        stderr = result.stderr or ""
        match = regexes.NIX_BUILD_GOT_HASH.search(stderr)
        if not match:
            raise BuildError(pname, result.returncode, stderr)

        new_hash = match.group(1)
        updater(recipe, pname, new_hash)

        if len(writer.pending_changes) >= before + 2:
            old_val = writer.pending_changes[before][1]
            writer.pending_changes[before] = (
                field_name,
                old_val,
                new_hash,
            )
            del writer.pending_changes[before + 1]
