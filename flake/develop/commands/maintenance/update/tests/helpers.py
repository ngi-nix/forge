"""Shared test helpers for the ``forge_update`` suite.

This module holds recipe text builders, recording fakes, and subprocess spies.
"""

import subprocess
from pathlib import Path
from typing import NamedTuple, Protocol, cast

import pytest

from forge_update.interfaces import HashUpdaterProtocol, VersionDetectorProtocol
from forge_update.recipe import RecipeWriter
from forge_update.types import PackageEntry, Recipe, VersionResult

HASH = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="

# The canonical "bump" result shared by tests that only need a new version/rev.
BUMP = VersionResult(version="2.0.0", rev="v2.0.0")

BROKEN_RECIPE = "this is not a recipe\n"

INHERITED_RECIPE = """\
{
  pkgs.demo = {
    inherit (config.pkgs.other) version;
  };
}
"""

# A minimal, realistic GitHub tag recipe. Kept as a module constant so tests
# can assert against the exact bytes that were written.
SIMPLE_RECIPE = f"""\
{{
  pkgs.demo = {{
    version = "1.2.3";

    homePage = "https://example.com/demo";
    license = {{
      spdx = "MIT";
      fullText = "MIT License";
    }};

    source = {{
      git = "github:example/demo/v1.2.3";
      hash = "{HASH}";
    }};

    build.builders.standard = {{
      enable = true;
      description = "Demo package";
    }};

    meta.mainProgram = "demo";
  }};
}}
"""

# The standard builder block used by the orchestration tests. The leading
# blank line separates it from the source block, matching their layout.
STANDARD_BUILDER = """\

    build.builders.standard = {
      enable = true;
    };
"""

MULTI_PACKAGE_RECIPE = """\
{
  pkgs.first = {
    version = "1.0.0";

    source = {
      git = "github:example/first/v1.0.0";
      hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
    };

    build.builders.standard = {
      enable = true;
    };
  };

  pkgs.second = {
    version = "1.0.0";

    source = {
      git = "github:example/second/v1.0.0";
      hash = "sha256-BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=";
    };

    build.builders.standard = {
      enable = true;
    };
  };
}
"""


def git_recipe(
    git: str = "github:owner/repo/v1.2.3",
    *,
    version: str = "1.2.3",
    hash: str = HASH,
    submodules: bool = False,
    builder: str = "",
) -> str:
    """Render a one-package recipe with a git source.

    ``builder`` is inserted verbatim between the source block and the closing
    braces, for tests that need an extra builder section.
    """
    submodules_line = "      submodules = true;\n" if submodules else ""
    return f"""\
{{
  pkgs.demo = {{
    version = "{version}";
    source = {{
      git = "{git}";
      hash = "{hash}";
{submodules_line}    }};
{builder}  }};
}}
"""


def url_recipe(
    url: str = "https://example.com/demo-1.2.3.tar.gz",
    *,
    version: str = "1.2.3",
    hash: str = HASH,
    builder: str = "",
) -> str:
    """Render a one-package recipe with a URL source."""
    return f"""\
{{
  pkgs.demo = {{
    version = "{version}";
    source = {{
      url = "{url}";
      hash = "{hash}";
    }};
{builder}  }};
}}
"""


def path_recipe(
    path: str = "./demo",
    *,
    version: str = "1.2.3",
    builder: str = "",
) -> str:
    """Render a one-package recipe with a local path source."""
    return f"""\
{{
  pkgs.demo = {{
    version = "{version}";
    source.path = {path};
{builder}  }};
}}
"""


class RecordingDetector(VersionDetectorProtocol, Protocol):
    """The detector members tests inspect."""

    calls: list[Recipe]


class RecordingUpdater(HashUpdaterProtocol, Protocol):
    """The updater members tests inspect."""

    source_calls: list[tuple[Recipe, PackageEntry]]
    field_calls: list[PackageEntry]
    update_calls: list[tuple[Recipe, PackageEntry]]
    call_order: list[str]


class FakeVersionDetector(RecordingDetector):
    """Record ``detect`` calls and return (or raise) fixed results.

    Pass a single result to return it on every call, or a list to return one
    result per call (raising exception entries instead of returning them).
    """

    def __init__(
        self, result: VersionResult | Exception | list[VersionResult | Exception]
    ) -> None:
        self.result = result
        self.calls: list[Recipe] = []

    def detect(self, recipe: Recipe) -> VersionResult:
        self.calls.append(recipe)
        result = self.result.pop(0) if isinstance(self.result, list) else self.result
        if isinstance(result, Exception):
            raise result
        return result


class FakeHashUpdater(RecordingUpdater):
    """Record hash-update calls; optionally raise during ``update_source``.

    The ``writer`` arguments match the real updater's interface but are
    ignored: this fake records calls instead of rewriting the recipe.
    """

    def __init__(
        self,
        field: str | None = "cargoHash",
        *,
        error: Exception | None = None,
    ) -> None:
        self.field = field
        self.error = error
        self.source_calls: list[tuple[Recipe, PackageEntry]] = []
        self.update_calls: list[tuple[Recipe, PackageEntry]] = []
        self.field_calls: list[PackageEntry] = []
        # The order in which ``main()`` reached each updater method.
        self.call_order: list[str] = []

    def update_source(
        self, recipe: Recipe, writer: RecipeWriter, pkg: PackageEntry
    ) -> None:
        self.source_calls.append((recipe, pkg))
        self.call_order.append("source")
        if self.error is not None:
            raise self.error

    def field_name(self, pkg: PackageEntry) -> str | None:
        self.field_calls.append(pkg)
        self.call_order.append("field")
        return self.field

    def update(self, recipe: Recipe, writer: RecipeWriter, pkg: PackageEntry) -> None:
        self.update_calls.append((recipe, pkg))
        self.call_order.append("builder")


class RunResult(NamedTuple):
    """The observable state after one ``main()`` run."""

    path: Path
    detector: RecordingDetector
    updater: RecordingUpdater
    code: int
    out: str
    err: str


# One recorded ``subprocess.run`` invocation: args and kwargs.
SubprocessCall = tuple[tuple[object, ...], dict[str, object]]


def call_argv(call: SubprocessCall) -> list[str]:
    """Return the command list of one recorded ``subprocess.run`` call.

    The spy stores each call as ``(args, kwargs)``, so the command is the
    first positional argument (e.g. ``["git", "add", <path>]``).

    The ``cast`` is only for the type checker: the recorder declares its
    positional arguments as ``object``, while every call site passes a
    ``list[str]``.
    """
    args, _kwargs = call
    return cast(list[str], args[0])


def call_kwargs(call: SubprocessCall) -> dict[str, object]:
    """Return the keyword arguments of one recorded ``subprocess.run`` call."""
    _args, kwargs = call
    return kwargs


def completed_process(
    returncode: int, stderr: str = "", stdout: str = ""
) -> subprocess.CompletedProcess[str]:
    """Build a ``CompletedProcess`` for a faked ``subprocess.run``."""
    return subprocess.CompletedProcess(
        args=["nix"], returncode=returncode, stdout=stdout, stderr=stderr
    )


def record_subprocess(
    monkeypatch: pytest.MonkeyPatch,
    result: object = None,
    *,
    error: BaseException | None = None,
) -> list[SubprocessCall]:
    """Replace ``subprocess.run`` with a recorder and return its call log.

    Nothing is executed: each call is appended as ``(args, kwargs)``. If
    ``error`` is given it is raised instead of returning ``result``.
    """
    calls: list[SubprocessCall] = []

    def fake(*args: object, **kwargs: object) -> object:
        calls.append((args, kwargs))
        if error is not None:
            raise error
        return result

    monkeypatch.setattr(subprocess, "run", fake)
    return calls
