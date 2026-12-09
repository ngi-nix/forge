from forge_lint.content import check

GOOD = {
    "recipePath": "recipes/apps/example/recipe.nix",
    "programs": {"enabled": True, "script": "example --version\n"},
    "services": {"enabled": True, "script": "curl localhost\n"},
    "hasIcon": True,
    "hasDocs": True,
    "categories": ["Development"],
    "endpoints": {"web": {"web": 8080}},
    "parameterPorts": [8080],
}


def messages(**changes) -> list[str]:
    return [v.message for v in check(GOOD | changes)]


def test_good():
    assert check(GOOD) == []


def test_missing_tests():
    assert messages(
        programs={"enabled": True, "script": ""},
        services={"enabled": True, "script": " \n"},
    ) == [
        "programs have no test (`test.programs.script`)",
        "services have no test (`test.services.script`)",
    ]


def test_disabled_runtime_needs_no_test():
    assert messages(services={"enabled": False, "script": ""}) == []


def test_missing_metadata():
    assert messages(hasIcon=False, hasDocs=False, categories=["Uncategorised"]) == [
        "no `icon`",
        "no `categories`",
        "no `links.docs`",
    ]


def test_endpoint_port():
    assert messages(endpoints={"server": {"api": 7019}}) == [
        "port `7019` of endpoint `server.api` is not a parameter"
    ]
