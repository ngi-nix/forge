# Usage:
#   nix-shell --run 'dev-docs'
{
  lib,
  gitMinimal,
  sphinxDevEnv,
  writeShellApplication,

  defaultListenPort ? 3001,
}:

writeShellApplication {
  name = "dev-docs";
  runtimeInputs = [
    gitMinimal
    sphinxDevEnv
  ];
  text = ''
    docsDir="$(git rev-parse --show-toplevel)/docs"

    exec sphinx-autobuild \
      -W \
      -d "$docsDir/build/doctrees" \
      --host "''${DOCS_HOST:-127.0.0.1}" \
      --port "''${listenPort:-${toString defaultListenPort}}" \
      "$docsDir" \
      "$docsDir/build/html" \
      "$@"
  '';
  derivationArgs.postCheck = ''
    ${lib.getExe gitMinimal} init -q "$TMPDIR/repo"
    (cd "$TMPDIR/repo" && "$target" --help >/dev/null)
  '';
  meta.description = "launch documentation development server";
}
