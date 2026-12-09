"""Check the style of a recipe file against the rules in `rules.py`."""

import re
import warnings
from collections.abc import Iterator
from dataclasses import dataclass
from fnmatch import fnmatchcase
from textwrap import indent

import tree_sitter_nix
from tree_sitter import Language, Node, Parser

from . import rules
from .rules import Block

with warnings.catch_warnings():
    # The Nix grammar returns the language pointer as `int`.
    warnings.simplefilter("ignore", DeprecationWarning)
    PARSER = Parser(Language(tree_sitter_nix.language()))

ATTRSET_TYPES = ("attrset_expression", "rec_attrset_expression")

HARD_CODED_PORT = re.compile(r"\b(?:localhost|127\.0\.0\.1):[0-9]+\b")


@dataclass(frozen=True)
class Violation:
    # `None` for violations of content checks, which have no line
    line: int | None
    rule: str
    message: str
    # Examples of the bad and the good style, for this violation
    bad: str = ""
    good: str = ""


@dataclass(frozen=True)
class Item:
    """A binding or `inherit` of an attribute set, with the comments above it."""

    node: Node
    path: tuple[str, ...]
    # First row of the item, or of the comments right above it.
    lead_row: int
    # Last row of the node before the item and its comments.
    previous_end_row: int | None
    ignored: bool

    @property
    def key(self) -> str:
        return self.path[0]

    @property
    def line(self) -> int:
        return self.node.start_point.row + 1

    @property
    def is_multiline(self) -> bool:
        return self.node.start_point.row != self.node.end_point.row

    @property
    def blank_line_before(self) -> bool:
        return (
            self.previous_end_row is not None
            and self.lead_row - self.previous_end_row > 1
        )

    @property
    def value(self) -> Node | None:
        return self.node.child_by_field_name("expression")


def text(node: Node) -> str:
    return node.text.decode()


def attrpath(binding: Node) -> tuple[str, ...]:
    path = binding.child_by_field_name("attrpath")
    return tuple(text(attr) for attr in path.children_by_field_name("attr"))


def unwrap_attrset(node: Node | None) -> Node | None:
    """The attribute set of a value: `{ ... }`, `( ... )`, or the right side of `//`."""
    while node is not None:
        if node.type in ATTRSET_TYPES:
            return node
        if node.type == "parenthesized_expression":
            node = node.child_by_field_name("expression")
        elif (
            node.type == "binary_expression"
            and text(node.child_by_field_name("operator")) == "//"
        ):
            node = node.child_by_field_name("right")
        else:
            return None
    return None


def descendants(node: Node, node_type: str) -> Iterator[Node]:
    for child in node.children:
        if child.type == node_type:
            yield child
        yield from descendants(child, node_type)


def binding_set_of(node: Node) -> Node | None:
    return next((c for c in node.named_children if c.type == "binding_set"), None)


def items(node: Node) -> list[Item]:
    """Bindings and `inherit`s of an attribute set or `let`, with their leading comments."""
    binding_set = binding_set_of(node)
    if binding_set is None:
        return []
    result = []
    comments: list[Node] = []
    previous_end_row = None
    for child in binding_set.children:
        if child.type == "comment":
            if (
                previous_end_row is not None
                and child.start_point.row == previous_end_row
                and not comments
            ):
                continue  # trailing comment of the previous item
            if comments and child.start_point.row != comments[-1].end_point.row + 1:
                previous_end_row = comments[-1].end_point.row  # separate comment
                comments = []
            comments.append(child)
            continue
        if child.type not in ("binding", "inherit", "inherit_from"):
            continue
        if comments and comments[-1].end_point.row + 1 != child.start_point.row:
            previous_end_row = comments[-1].end_point.row  # separate comment
            comments = []
        path = attrpath(child) if child.type == "binding" else ("inherit",)
        result.append(
            Item(
                node=child,
                path=path,
                lead_row=(
                    comments[0].start_point.row if comments else child.start_point.row
                ),
                previous_end_row=previous_end_row,
                ignored=any(rules.IGNORE_COMMENT in text(c) for c in comments),
            )
        )
        comments = []
        previous_end_row = child.end_point.row
    return result


def child_block(block: Block, path: tuple[str, ...]) -> Block | None:
    for pattern, child in block.children.items():
        if fnmatchcase(".".join(path), pattern):
            return child
    return None


def is_child_prefix(block: Block, path: tuple[str, ...]) -> bool:
    """Whether `path` is a proper prefix of a child path (e.g. `components`)."""
    return any(
        len(pattern.split(".")) > len(path)
        and all(fnmatchcase(p, q) for p, q in zip(path, pattern.split(".")))
        for pattern in block.children
    )


def display(item: Item) -> str:
    return ".".join(item.path)


# Brackets of multi-line values in the examples, by node type.
BRACKETS = {
    "list_expression": ("[", "]"),
    "indented_string_expression": ("''", "''"),
    "rec_attrset_expression": ("rec {", "}"),
}


def snippet(item: Item, name: str | None = None) -> str:
    """Short form of an item for the examples, single-line or multi-line as the item."""
    if item.path == ("inherit",):
        return "inherit ...;"
    name = name or display(item)
    if not item.is_multiline:
        return f"{name} = ...;"
    value_type = item.value.type if item.value is not None else None
    start, end = BRACKETS.get(value_type, ("{", "}"))
    return f"{name} = {start}\n  ...\n{end};"


def join(snippets: list[str], blank_lines: bool = False) -> str:
    return ("\n\n" if blank_lines else "\n").join(snippets)


def nested_block(name: str, snippets: list[str]) -> str:
    """A nested block with the snippets, multi-line ones separated by blank lines."""
    body = snippets[0] if snippets else ""
    for previous, snippet_ in zip(snippets, snippets[1:]):
        multiline = "\n" in previous or "\n" in snippet_
        body += ("\n\n" if multiline else "\n") + snippet_
    return f"{name} = {{\n" + indent(body, "  ") + "\n};"


def let_example(names: list[str]) -> str:
    return "let\n" + indent(join([f"{name} = ...;" for name in names]), "  ") + "\nin"


class Linter:
    def __init__(self) -> None:
        self.violations: list[Violation] = []

    def report(
        self, item: Item, rule: str, message: str, bad: str = "", good: str = ""
    ) -> None:
        self.violations.append(Violation(item.line, rule, message, bad, good))

    def check_order(self, block: Block, block_items: list[Item]) -> None:
        order = block.key_order
        last: Item | None = None
        for item in block_items:
            if item.ignored or item.key not in order:
                continue
            if last is not None and order.index(item.key) < order.index(last.key):
                blank_lines = item.is_multiline or last.is_multiline
                self.report(
                    item,
                    "order",
                    f"`{display(item)}` should come before `{display(last)}`",
                    bad=join([snippet(last), snippet(item)], blank_lines),
                    good=join([snippet(item), snippet(last)], blank_lines),
                )
                continue
            last = item

    def check_top_level_blank_lines(
        self, block: Block, block_items: list[Item]
    ) -> None:
        for previous, item in zip(block_items, block_items[1:]):
            if previous.ignored or item.ignored:
                continue
            pair = [snippet(previous), snippet(item)]
            if item.key in block.header and previous.key in block.header:
                if item.blank_line_before:
                    self.report(
                        item,
                        "blank-line",
                        f"no blank line before `{display(item)}` in the header",
                        bad=join(pair, blank_lines=True),
                        good=join(pair),
                    )
            elif item.key in block.body and not item.blank_line_before:
                self.report(
                    item,
                    "blank-line",
                    f"blank line expected before `{display(item)}`",
                    bad=join(pair),
                    good=join(pair, blank_lines=True),
                )

    def check_nested_blank_lines(self, block_items: list[Item]) -> None:
        for previous, item in zip(block_items, block_items[1:]):
            if previous.ignored or item.ignored:
                continue
            multiline = item.is_multiline or previous.is_multiline
            pair = [snippet(previous), snippet(item)]
            if multiline and not item.blank_line_before:
                self.report(
                    item,
                    "blank-line",
                    f"blank line expected before `{display(item)}` (multi-line value)",
                    bad=join(pair),
                    good=join(pair, blank_lines=True),
                )
            elif not multiline and item.blank_line_before:
                self.report(
                    item,
                    "blank-line",
                    f"no blank line expected before `{display(item)}` (single-line values)",
                    bad=join(pair, blank_lines=True),
                    good=join(pair),
                )

    def check_nesting(self, block: Block, block_items: list[Item]) -> None:
        reported = set()
        for item in block_items:
            if item.ignored or item.key in reported:
                continue
            if item.key in block.nested and len(item.path) > 1:
                reported.add(item.key)
                dotted = [
                    i for i in block_items if i.key == item.key and len(i.path) > 1
                ]
                self.report(
                    item,
                    "nesting",
                    f"write `{item.key}` as one nested block: `{item.key} = {{ ... }};`",
                    bad=join([snippet(i) for i in dotted]),
                    good=nested_block(
                        item.key,
                        [snippet(i, ".".join(i.path[1:])) for i in dotted],
                    ),
                )
            elif (
                item.key in block.dotted
                and len(item.path) == 1
                and unwrap_attrset(item.value) is not None
            ):
                reported.add(item.key)
                inner = items(unwrap_attrset(item.value))
                self.report(
                    item,
                    "nesting",
                    f"write `{item.key}` with dotted paths: `{item.key}.<name> = ...;`",
                    bad=nested_block(item.key, [snippet(i) for i in inner]),
                    good=join([snippet(i, f"{item.key}.{display(i)}") for i in inner]),
                )

    def check_block(
        self, block: Block, attrset: Node, prefix: tuple[str, ...] = ()
    ) -> None:
        """Check an attribute set of `block`, nested at `prefix` in it (e.g. `components`)."""
        block_items = items(attrset)
        # Order and nesting are checked for the keys of the block, not inside a
        # prefix like `components = { ... };`.
        if not prefix:
            self.check_order(block, block_items)
            self.check_nesting(block, block_items)
        if block.is_top_level and not prefix:
            self.check_top_level_blank_lines(block, block_items)
        else:
            self.check_nested_blank_lines(block_items)
        for item in block_items:
            if not item.ignored:
                self.check_value(block, prefix + item.path, item.value)

    def check_value(
        self, block: Block, path: tuple[str, ...], value: Node | None
    ) -> None:
        attrset = unwrap_attrset(value)
        if attrset is None:
            return
        child = child_block(block, path)
        # Only blocks with rules are checked, other values are left to the author.
        if child is not None:
            self.check_block(child, attrset)
        elif is_child_prefix(block, path):
            self.check_block(block, attrset, prefix=path)

    def check_let(self, let: Node) -> None:
        let_items = [item for item in items(let) if item.path != ("inherit",)]
        names = [item.key for item in let_items]
        expected = [name for name in rules.LET_ORDER if name in names]
        if names[: len(expected)] != expected:
            others = [name for name in names if name not in expected]
            self.report(
                let_items[0],
                "let-order",
                "the `let` starts with " + ", ".join(f"`{name}`" for name in expected),
                bad=let_example(names),
                good=let_example(expected + others),
            )

    def check_recipe(self, root: Node) -> None:
        node = root.named_children[0] if root.named_children else None
        if node is not None and node.type == "function_expression":
            node = node.child_by_field_name("body")
        if node is not None and node.type == "let_expression":
            self.check_let(node)
            node = node.child_by_field_name("body")
        attrset = unwrap_attrset(node)
        if attrset is None:
            return
        recipe_items = items(attrset)
        self.check_nested_blank_lines(recipe_items)
        for item in recipe_items:
            if item.ignored:
                continue
            block = next(
                (
                    block
                    for pattern, block in rules.RECIPE.items()
                    if fnmatchcase(".".join(item.path), pattern)
                ),
                None,
            )
            attrset = unwrap_attrset(item.value)
            if block is not None and attrset is not None:
                self.check_block(block, attrset)
                if block is rules.APP:
                    self.check_hard_coded_ports(attrset)

    def check_hard_coded_ports(self, app: Node) -> None:
        """Report `localhost:<port>` in the text of `usage` and `test` of an app.

        Only apps with services have ports as parameters or endpoints. Programs
        are started with the ports of the examples.
        """
        app_items = items(app)
        if not any(item.key == "services" for item in app_items):
            return
        for item in app_items:
            if item.ignored or item.key not in rules.HARD_CODED_PORT_KEYS:
                continue
            # A port from an interpolation (`localhost:${...}`) is not in a fragment.
            for fragment in descendants(item.node, "string_fragment"):
                fragment_text = text(fragment)
                for match in HARD_CODED_PORT.finditer(fragment_text):
                    host = match.group().rsplit(":", 1)[0]
                    port = (
                        "app.parameters.<name>"
                        if item.key == "test"
                        else "app.services.components.<name>.endpoints.<name>.forwardedPort"
                    )
                    line = fragment.start_point.row + 1
                    line += fragment_text[: match.start()].count("\n")
                    self.violations.append(
                        Violation(
                            line,
                            "hard-coded-port",
                            f"hard-coded port `{match.group()}`,"
                            " use a parameter or an endpoint port",
                            bad=match.group(),
                            good=f"{host}:${{toString {port}}}",
                        )
                    )


def lint(source: bytes) -> list[Violation]:
    tree = PARSER.parse(source)
    linter = Linter()
    linter.check_recipe(tree.root_node)
    return sorted(linter.violations, key=lambda v: v.line)
