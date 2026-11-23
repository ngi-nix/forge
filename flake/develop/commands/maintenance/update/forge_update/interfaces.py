"""Protocols for the collaborators injected into ``main()``.

``main()`` takes its version detector and hash updater as keyword arguments so
tests can inject fakes without patching the real implementations.

The concrete classes inherit these protocols, which declares the expected
shape. Type checkers can verify that the signatures match; Python itself does
not enforce protocol conformance at runtime. A checker is not wired into CI
yet.

Further reading:
- https://peps.python.org/pep-0544/ (Protocols: structural subtyping)
- https://docs.python.org/3/library/typing.html#typing.Protocol
- https://typing.python.org/en/latest/reference/protocols.html
"""

from typing import Protocol

from .recipe import RecipeWriter
from .types import PackageEntry, Recipe, VersionResult


class VersionDetectorProtocol(Protocol):
    """Resolve the latest upstream version of a recipe.

    The concrete implementation is
    :class:`forge_update.version.GitVersionDetector`.
    """

    def detect(self, recipe: Recipe) -> VersionResult: ...


class HashUpdaterProtocol(Protocol):
    """Rewrite recipe hashes by querying upstream builds.

    The concrete implementation is
    :class:`forge_update.builder.NixBuildHashUpdater`.
    """

    def update_source(
        self, recipe: Recipe, writer: RecipeWriter, pkg: PackageEntry
    ) -> None: ...

    def field_name(self, pkg: PackageEntry) -> str | None: ...

    def update(
        self, recipe: Recipe, writer: RecipeWriter, pkg: PackageEntry
    ) -> None: ...
