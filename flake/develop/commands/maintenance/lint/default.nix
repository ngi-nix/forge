{
  python3,
  gitMinimal,
}:
python3.pkgs.buildPythonApplication {
  pname = "forge-lint";
  version = "0.0.0";
  pyproject = true;

  src = ./.;

  build-system = with python3.pkgs; [
    setuptools
  ];

  dependencies = [
    gitMinimal
    python3.pkgs.tree-sitter
    python3.pkgs.tree-sitter-grammars.tree-sitter-nix
  ];

  nativeCheckInputs = with python3.pkgs; [
    pytestCheckHook
  ];

  meta.description = "check the style of application recipes";
}
