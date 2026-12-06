#!/usr/bin/env bash
show_help() {
  cat >&2 <<'HELP'
Make `<file>.schema.json` in the current directory, the JSON Schema of the
configuration file <file>, from the definition of the file in the source of a
program.

  config-schema go <package> <file> <directory> <type> <tag> [<prepare>]
      Go programs that decode the file into a struct. The command adds
      `github.com/invopop/jsonschema` and a file in the Go package
      <directory>. The `init` function of that file writes the schema of the
      Go type <type>, and stops the program. The names of the fields come
      from the struct tag <tag>, for example `toml` or `yaml`. The
      descriptions come from the comments of the types and fields.

The source is `.#pkgs.<package>.src` of the forge repository that contains the
current directory. The program builds in `nix develop .#pkgs.<package>`, after
the shell command <prepare> runs in the source, for example to make files that
the build of the package makes.

The `$comment` of the schema records the command and the version of the
package, for the flake check `spec-versions`.

  config-schema schemastore <package> <file> <schema> [<repository> [<ref>]]
      Programs with a schema in SchemaStore. The command downloads
      `src/schemas/json/<schema>.json` from the commit <ref> of the GitHub
      repository <repository>. The defaults are `SchemaStore/schemastore` and
      `master`. The `$comment` also records the URL of the commit. Run the
      command again to get the schema of the newest commit of a branch.
HELP
  exit 1
}

[ "$#" -ge 1 ] || show_help
kind=$1
case $kind in
go) [ "$#" -eq 6 ] || [ "$#" -eq 7 ] || show_help ;;
schemastore) [ "$#" -ge 4 ] && [ "$#" -le 6 ] || show_help ;;
*) show_help ;;
esac
package=$2
file=$3
quote() {
  if [[ $1 =~ ^[A-Za-z0-9_./:=,+-]+$ ]]; then
    printf '%s' "$1"
  else
    printf "'%s'" "${1//\'/\'\\\'\'}"
  fi
}
command_line=config-schema
for argument in "$@"; do
  command_line+=" $(quote "$argument")"
done
output=$PWD
forge=$(git rev-parse --show-toplevel)

work=$(mktemp --directory)
trap 'chmod --recursive u+w "$work"; rm --recursive --force "$work"' EXIT

schema=$work/schema.json
origin=

case $kind in
go)
  src=$(nix build "$forge#pkgs.$package.src" --no-link --print-out-paths)
  if [ -d "$src" ]; then
    cp --recursive --no-preserve=mode "$src" "$work/src"
  else
    mkdir "$work/src"
    tar --extract --file "$src" --directory "$work/src" --strip-components=1
    chmod --recursive u+w "$work/src"
  fi
  directory=$4 type=$5 tag=$6 prepare=${7:-}
  go_package=$(awk '/^package / { print $2; exit }' "$work/src/$directory"/*.go)
  # `reflect` gives the package path `main` to the types of a command. The
  # keys of the comments must agree with the package path of <type>.
  if [ "$go_package" = main ]; then
    comments_base=main
  else
    comments_base="\$(go list -f '{{.ImportPath}}' .)"
  fi
  cat >"$work/src/$directory/zz_config_schema.go" <<GO
package $go_package

import (
	"encoding/json"
	"os"

	"github.com/invopop/jsonschema"
)

func init() {
	path := os.Getenv("CONFIG_SCHEMA")
	if path == "" {
		return
	}
	reflector := &jsonschema.Reflector{
		FieldNameTag: "$tag",
		// Only fields with the tag \`jsonschema:"required"\` are required.
		RequiredFromJSONSchemaTags: true,
		// Put the schemas of all types in place, without \`\$defs\`.
		DoNotReference: true,
		ExpandedStruct: true,
	}
	if err := reflector.AddGoComments(os.Getenv("CONFIG_SCHEMA_COMMENTS"), "."); err != nil {
		panic(err)
	}
	schema := reflector.Reflect(new($type))
	schema.ID = ""
	data, err := json.MarshalIndent(schema, "", "  ")
	if err != nil {
		panic(err)
	}
	if err := os.WriteFile(path, append(data, '\n'), 0o644); err != nil {
		panic(err)
	}
	os.Exit(0)
}
GO
  build="cd '$directory' && export GOPROXY=https://proxy.golang.org,direct GOFLAGS=-mod=mod && go get github.com/invopop/jsonschema@v0.13.0 && go mod tidy && go build -mod=mod -o '$work/program' . && CONFIG_SCHEMA='$schema' CONFIG_SCHEMA_COMMENTS=$comments_base '$work/program'"
  (cd "$work/src" && nix develop "$forge#pkgs.$package" --command bash -euo pipefail -c "$prepare
$build")
  ;;
schemastore)
  name=$4 repository=${5:-SchemaStore/schemastore} ref=${6:-master}
  if [[ $ref =~ ^[0-9a-f]{40}$ ]]; then
    rev=$ref
  else
    rev=$(git ls-remote "https://github.com/$repository" "refs/heads/$ref" "refs/tags/$ref" | awk '{ print $1; exit }')
    [ -n "$rev" ] || {
      echo "The repository $repository has no branch or tag $ref." >&2
      exit 1
    }
  fi
  path=src/schemas/json/$name.json
  curl --fail --silent --show-error --location --output "$schema" \
    "https://raw.githubusercontent.com/$repository/$rev/$path"
  origin="From \`$path\` of https://github.com/$repository/tree/$rev. "
  ;;
esac

# `$comment` records the command and the version of the package. The check
# `spec-versions` of the flake compares the version with the package.
version=$(nix eval --raw "$forge#pkgs.$package.version")
jq --arg comment "${origin}Made by \`$command_line\` from the source of $package $version." \
  '{"$comment": $comment} + del(."$comment")' "$schema" >"$output/$file.schema.json"
echo "Wrote $output/$file.schema.json" >&2
