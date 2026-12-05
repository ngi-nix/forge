show_help() {
  cat >&2 <<'HELP'
Make `<program>.usage.kdl` and `<program>.usage.json` in the current directory
from the command line definition in the source of a program.

  usage-spec clap <package> <program> <file> <line> <command> [<prepare>]
      Rust programs that use clap 4. The command adds `clap_usage`, and puts
      code before the first line of <file> that contains <line>. The code
      writes the spec of the Rust expression <command>, of type
      `clap::Command`, and stops the program.

  usage-spec cobra <package> <program> <directory> <command> [<prepare>]
      Go programs that use cobra. The command adds the cobra integration of
      `usage` and a file in the Go package <directory>. The `init` function of
      that file writes the spec of the Go expression <command>, of type
      `*cobra.Command`, and stops the program.

The source is `.#pkgs.<package>.src` of the forge repository that contains the
current directory. The program builds in `nix develop .#pkgs.<package>`, after
the shell command <prepare> runs in the source, for example to make files that
the build of the package makes.
HELP
  exit 1
}

[ "$#" -ge 1 ] || show_help
kind=$1
case $kind in
clap) [ "$#" -eq 6 ] || [ "$#" -eq 7 ] || show_help ;;
cobra) [ "$#" -eq 5 ] || [ "$#" -eq 6 ] || show_help ;;
*) show_help ;;
esac
package=$2
program=$3
output=$PWD
forge=$(git rev-parse --show-toplevel)

work=$(mktemp --directory)
trap 'chmod --recursive u+w "$work"; rm --recursive --force "$work"' EXIT

src=$(nix build "$forge#pkgs.$package.src" --no-link --print-out-paths)
if [ -d "$src" ]; then
  cp --recursive --no-preserve=mode "$src" "$work/src"
else
  mkdir "$work/src"
  tar --extract --file "$src" --directory "$work/src" --strip-components=1
  chmod --recursive u+w "$work/src"
fi
spec=$work/$program.usage.kdl

case $kind in
clap)
  file=$4 line=$5 command=$6 prepare=${7:-}
  code="if let Some(path) = std::env::var_os(\"USAGE_SPEC\") { let mut command: clap::Command = $command; let mut file = std::fs::File::create(path).expect(\"usage spec file\"); clap_usage::generate(&mut command, \"$program\", &mut file); std::process::exit(0); }"
  awk -v line="$line" -v code="$code" '
      !done && index($0, line) { print code; done = 1 }
      { print }
      END { exit !done }
    ' "$work/src/$file" >"$work/patched" || {
    echo "No line with \"$line\" in $file" >&2
    exit 1
  }
  mv "$work/patched" "$work/src/$file"
  build="cargo add clap_usage && cargo build --bin '$program' && USAGE_SPEC='$spec' ./target/debug/'$program'"
  ;;
cobra)
  directory=$4 command=$5 prepare=${6:-}
  go_package=$(awk '/^package / { print $2; exit }' "$work/src/$directory"/*.go)
  # Go runs the `init` functions of a package in the order of the file
  # names. Thus, the other files add their commands before this file runs.
  cat >"$work/src/$directory/zz_usage_spec.go" <<GO
package $go_package

import (
	"os"

	cobra_usage "github.com/jdx/usage/integrations/cobra"
)

func init() {
	if path := os.Getenv("USAGE_SPEC"); path != "" {
		if err := cobra_usage.GenerateToFile($command, path); err != nil {
			panic(err)
		}
		os.Exit(0)
	}
}
GO
  build="go get github.com/jdx/usage/integrations/cobra && go mod tidy && go build -o '$work/$program' . && USAGE_SPEC='$spec' '$work/$program'"
  ;;
esac

(cd "$work/src" && nix develop "$forge#pkgs.$package" --command bash -euo pipefail -c "$prepare
$build")

cp "$spec" "$output/$program.usage.kdl"
usage generate json --file "$spec" >"$output/$program.usage.json"
echo "Wrote $output/$program.usage.kdl and $output/$program.usage.json" >&2
