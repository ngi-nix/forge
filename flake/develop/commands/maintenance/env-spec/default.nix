{
  writeShellApplication,
  fetchzip,
  nodejs,
}:

let
  # The parser of env-spec files of varlock. It has no dependencies.
  parser = fetchzip {
    url = "https://registry.npmjs.org/@env-spec/parser/-/parser-0.6.3.tgz";
    hash = "sha256-yJ584CdBLh+Wj4F8CyQ1H8Z8X0q+qYzje+ucyesC89U=";
  };
in
(writeShellApplication {
  name = "env-spec";
  runtimeInputs = [ nodejs ];
  text = ''
    if [ "$#" -eq 0 ]; then
      echo "Usage: env-spec <name>.env.schema..." >&2
      echo "Write <name>.env.json, the JSON of \`process.environment\`, next to each <name>.env.schema." >&2
      exit 1
    fi
    for schema in "$@"; do
      json="''${schema%.schema}.json"
      node ${./env-spec.mjs} ${parser}/dist/index.mjs "$schema" >"$json.tmp"
      mv "$json.tmp" "$json"
      echo "Wrote $json" >&2
    done
  '';
}).overrideAttrs
  (_: {
    meta.description = "make the JSON of `process.environment` from an env-spec file";
  })
