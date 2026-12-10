"""Style rules of app and package recipes, as data.

Keys are the first segments of attribute paths, relative to their block. Unknown
keys are allowed, and their order is not checked.
"""

from dataclasses import dataclass, field


@dataclass(frozen=True)
class Block:
    # Top-level blocks: keys without blank lines between them, and keys each after
    # a blank line. Their order is `header` then `body`.
    header: tuple[str, ...] = ()
    body: tuple[str, ...] = ()
    # Nested blocks: order of the keys. A blank line separates multi-line values.
    order: tuple[str, ...] = ()
    # Keys written as one nested block (`process = { ... };`).
    nested: tuple[str, ...] = ()
    # Keys written with dotted paths (`components.<name> = { ... };`).
    dotted: tuple[str, ...] = ()
    # Blocks of child attribute paths, where `*` matches any name.
    children: dict[str, "Block"] = field(default_factory=dict)

    @property
    def is_top_level(self) -> bool:
        return bool(self.header or self.body)

    @property
    def key_order(self) -> tuple[str, ...]:
        return self.header + self.body + self.order


PROCESS = Block(
    order=(
        "configData",
        "command",
        "argv",
        "environment",
        "preStart",
        "packages",
        "user",
    ),
)

COMPONENT = Block(
    order=("process", "secrets", "endpoints", "healthcheck", "dependsOn"),
    nested=("process",),
    children={"process": PROCESS},
)

SERVICES = Block(
    order=("components", "resources", "runtimes"),
    nested=("runtimes",),
    dotted=("components",),
    children={"components.*": COMPONENT},
)

PROGRAMS = Block(
    order=("mainPackage", "packages", "runtimes"),
    dotted=("runtimes",),
)

APP = Block(
    header=(
        "displayName",
        "description",
        "categories",
        "longDescription",
        "usage",
        "maintainers",
        "broken",
        "unfree",
    ),
    body=(
        "icon",
        "data",
        "links",
        "ngi",
        "programs",
        "parameters",
        "services",
        "test",
    ),
    dotted=("test",),
    children={"programs": PROGRAMS, "services": SERVICES},
)

PACKAGE = Block(
    header=(
        "version",
        "description",
        "homePage",
        "mainProgram",
        "license",
        "inherit",
        "broken",
        "unfree",
    ),
    body=("source", "build", "test"),
    dotted=("build",),
)

# Blocks of the recipe attribute set.
RECIPE = {"apps.*": APP, "pkgs.*": PACKAGE}

# First bindings of the recipe `let`, in this order.
LET_ORDER = ("app", "usageSnippets")

# Comment which skips the checks of the binding below it, and of its block.
IGNORE_COMMENT = "forge-lint: ignore"

# Keys of app blocks whose text must not contain hard-coded ports
# (`localhost:8080`), but use parameters or endpoint ports.
HARD_CODED_PORT_KEYS = ("usage", "test")
