"""Check the content of an application, from its evaluated configuration.

The data of each application comes from `content.nix`.
"""

import json
from pathlib import Path

from .lint import Violation

# Applied to the `apps` output of the flake, with the names of the applications.
EVAL_FILE = Path(__file__).with_name("content.nix")


def eval_expression(names: list[str]) -> str:
    """The `--apply` expression of `nix eval`, returning the data of the apps."""
    # JSON strings of app names (letters, digits and `-`) are Nix strings.
    names_list = " ".join(json.dumps(name) for name in names)
    return f"apps: ({EVAL_FILE.read_text()}) apps [ {names_list} ]"


def check(data: dict) -> list[Violation]:
    violations = []

    def report(rule: str, message: str, bad: str, good: str) -> None:
        violations.append(Violation(None, rule, message, bad, good))

    for runtime in ("programs", "services"):
        if data[runtime]["enabled"] and not data[runtime]["script"].strip():
            report(
                "missing-test",
                f"{runtime} have no test (`test.{runtime}.script`)",
                bad=f"# no test.{runtime}.script",
                good=f"test.{runtime}.script = ''\n  ...\n'';",
            )
    if not data["hasIcon"]:
        report(
            "missing-metadata",
            "no `icon`",
            bad="# no icon",
            good="icon = ./icon.svg;",
        )
    if data["categories"] == ["Uncategorised"]:
        report(
            "missing-metadata",
            "no `categories`",
            bad="# no categories",
            good="categories = with forge-lib.categories; [ ... ];",
        )
    if not data["hasDocs"]:
        report(
            "missing-metadata",
            "no `links.docs`",
            bad="links = {\n  website = ...;\n};",
            good="links = {\n  website = ...;\n  docs = ...;\n};",
        )
    for component, endpoints in data["endpoints"].items():
        for endpoint, port in endpoints.items():
            if port not in data["parameterPorts"]:
                report(
                    "endpoint-port",
                    f"port `{port}` of endpoint `{component}.{endpoint}`"
                    " is not a parameter",
                    bad=f"endpoints.{endpoint}.port = {port};",
                    good=f"endpoints.{endpoint}.port = app.parameters.port;",
                )
    return violations
