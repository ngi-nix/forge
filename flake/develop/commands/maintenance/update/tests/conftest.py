"""Shared fixtures for the ``forge_update`` test suite.

The suite exercises the real :class:`RecipeParser` and :class:`RecipeWriter`
against temporary files. Fakes for the injected boundaries live in
``tests/helpers.py`` and are passed through ``main()``'s keyword arguments.

Note that a few tests still patch classes directly where injection is
not available (e.g. ``RecipeWriter.apply_text``, detector internals, and the
default updater constructor).
"""

from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path
from typing import Callable

import pytest
from helpers import (
    SIMPLE_RECIPE,
    FakeHashUpdater,
    FakeVersionDetector,
    SubprocessCall,
    record_subprocess,
)

import forge_update.__main__ as main_module
from forge_update.types import VersionResult


@pytest.fixture
def recipes_root(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    """Create ``<tmp>/recipes/pkgs`` and run the test from ``<tmp>``."""
    root = tmp_path / "recipes" / "pkgs"
    root.mkdir(parents=True)
    monkeypatch.chdir(tmp_path)
    return root


@pytest.fixture
def make_recipe(recipes_root: Path) -> Callable[[str, str], Path]:
    """Write ``<root>/<name>/recipe.nix`` and return its path."""

    def _make(name: str, text: str) -> Path:
        recipe_dir = recipes_root / name
        recipe_dir.mkdir(parents=True, exist_ok=True)
        path = recipe_dir / "recipe.nix"
        _ = path.write_text(text)
        return path

    return _make


@pytest.fixture
def simple_recipe_text() -> str:
    return SIMPLE_RECIPE


@pytest.fixture
def fake_detector() -> Callable[
    [VersionResult | Exception | list[VersionResult | Exception]],
    FakeVersionDetector,
]:
    """Factory for a recording detector with fixed result(s)."""

    def _make(
        result: VersionResult | Exception | list[VersionResult | Exception],
    ) -> FakeVersionDetector:
        return FakeVersionDetector(result)

    return _make


@pytest.fixture
def fake_updater() -> Callable[..., FakeHashUpdater]:
    """Factory for a recording hash updater."""

    def _make(
        field: str | None = "cargoHash", *, error: Exception | None = None
    ) -> FakeHashUpdater:
        return FakeHashUpdater(field, error=error)

    return _make


@pytest.fixture
def run_main(
    capsys: pytest.CaptureFixture[str],
) -> Callable[..., tuple[int, str, str]]:
    """Run ``main()`` with injected fakes, normalizing exit styles.

    ``main()`` raises ``SystemExit`` for the no-args and ``--all`` conflict
    paths, but returns an ``int`` otherwise. This helper collapses both into a
    single exit code.
    """

    def _run(
        argv: list[str],
        *,
        detector: FakeVersionDetector | None = None,
        hash_updater: FakeHashUpdater | None = None,
    ) -> tuple[int, str, str]:
        try:
            code = main_module.main(argv, detector=detector, hash_updater=hash_updater)
        except SystemExit as exc:
            code = exc.code if isinstance(exc.code, int) else 0
        captured = capsys.readouterr()
        return code, captured.out, captured.err

    return _run


@pytest.fixture(autouse=True)
def stable_env(monkeypatch: pytest.MonkeyPatch) -> None:
    """Force plain, width-stable output for every test."""
    monkeypatch.setenv("NO_COLOR", "1")
    monkeypatch.setenv("COLUMNS", "80")
    monkeypatch.setattr(sys.stdout, "isatty", lambda: False)


@pytest.fixture
def git_spy(monkeypatch: pytest.MonkeyPatch) -> list[SubprocessCall]:
    """Replace ``subprocess.run`` with a recorder; return its call log.

    Nothing is executed: each call is appended as ``(args, kwargs)``, so
    tests can assert on the commands or on the log. For example,
    when ``main()`` must not touch git, the log should be empty.

    Note that the patch is global for all ``subprocess`` use in the test.
    """
    return record_subprocess(monkeypatch)


@pytest.fixture
def git_repo(tmp_path: Path, make_recipe: Callable[[str, str], Path]) -> Path:
    """A temporary git repository with one committed recipe."""
    if shutil.which("git") is None:
        pytest.skip("git is not available")

    recipe = make_recipe("demo", SIMPLE_RECIPE)

    def git(*args: str) -> None:
        subprocess.run(
            ["git", *args],
            cwd=tmp_path,
            check=True,
            capture_output=True,
            text=True,
        )

    git("init", "-q")
    git("config", "user.name", "forge tests")
    git("config", "user.email", "tests@example.invalid")
    git("config", "commit.gpgsign", "false")
    git("add", str(recipe.relative_to(tmp_path)))
    git("commit", "-q", "-m", "initial")
    return tmp_path


@pytest.fixture
def assert_no_hash_calls() -> Callable[[FakeHashUpdater], None]:
    """Assert an updater was never asked to touch source or builder hashes."""

    def _assert(updater: FakeHashUpdater) -> None:
        assert updater.source_calls == []
        assert updater.update_calls == []

    return _assert


@pytest.fixture
def subprocess_raises(
    monkeypatch: pytest.MonkeyPatch,
) -> Callable[[BaseException], None]:
    """Replace ``subprocess.run`` with a caller that raises ``exc``."""

    def _raises(exc: BaseException) -> None:
        _ = record_subprocess(monkeypatch, error=exc)

    return _raises


@pytest.fixture
def subprocess_returns(
    monkeypatch: pytest.MonkeyPatch,
) -> Callable[[subprocess.CompletedProcess[str]], None]:
    """Replace ``subprocess.run`` with a caller that returns ``result``."""

    def _returns(result: subprocess.CompletedProcess[str]) -> None:
        _ = record_subprocess(monkeypatch, result)

    return _returns
