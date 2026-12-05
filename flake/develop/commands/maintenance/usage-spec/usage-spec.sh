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

  usage-spec flag <package> <program> <file> <line> <flagset> <commands> [<prepare>]
      Go programs that use the package `flag` of the standard library. The
      command adds a file in the Go package of <file>, and puts code before
      the first line of <file> that contains <line>. The code writes the spec
      of the flags of the Go expression <flagset>, of type `*flag.FlagSet`,
      and stops the program. <commands> is the subcommand of <flagset>, as
      words separated by spaces, or empty for the flags of the program. The
      program gets <commands> as arguments.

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
flag) [ "$#" -eq 7 ] || [ "$#" -eq 8 ] || show_help ;;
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
flag)
  file=$4 line=$5 flagset=$6 commands=$7 prepare=${8:-}
  directory=$(dirname "$file")
  go_package=$(awk '/^package / { print $2; exit }' "$work/src/$file")
  awk -v line="$line" -v code="forgeUsageSpec($flagset)" '
      !done && index($0, line) { print code; done = 1 }
      { print }
      END { exit !done }
    ' "$work/src/$file" >"$work/patched" || {
    echo "No line with \"$line\" in $file" >&2
    exit 1
  }
  mv "$work/patched" "$work/src/$file"
  # The package `flag` has no subcommands. Thus, the spec puts the flags in
  # the subcommand <commands>.
  cat >"$work/src/$directory/zz_usage_spec.go" <<GO
package $go_package

import (
	"flag"
	"os"
	"strconv"
	"strings"
)

// forgeUsageSpec writes the usage spec of the flags of set to the file
// \$USAGE_SPEC and stops the program. If the variable is not set, it does
// nothing.
func forgeUsageSpec(set *flag.FlagSet) {
	path := os.Getenv("USAGE_SPEC")
	if path == "" {
		return
	}
	var spec strings.Builder
	spec.WriteString("bin " + strconv.Quote("$program") + "\n")
	indent := ""
	commands := strings.Fields("$commands")
	for _, command := range commands {
		spec.WriteString(indent + "cmd " + strconv.Quote(command) + " {\n")
		indent += "    "
	}
	set.VisitAll(func(f *flag.Flag) {
		// The package accepts one or two dashes. usage requires one dash
		// for a name of one letter, and two dashes for other names.
		usage := "--" + f.Name
		if len(f.Name) == 1 {
			usage = "-" + f.Name
		}
		// The value name is empty for a boolean flag.
		value, help := flag.UnquoteUsage(f)
		if value != "" {
			usage += " <" + value + ">"
		}
		spec.WriteString(indent + "flag " + strconv.Quote(usage) + " help=" + strconv.Quote(help))
		if value != "" && f.DefValue != "" {
			spec.WriteString(" default=" + strconv.Quote(f.DefValue))
		}
		spec.WriteString("\n")
	})
	for range commands {
		indent = indent[4:]
		spec.WriteString(indent + "}\n")
	}
	if err := os.WriteFile(path, []byte(spec.String()), 0o644); err != nil {
		panic(err)
	}
	os.Exit(0)
}
GO
  # Use the Go modules of the package, because the build of the package
  # replaces the directory `vendor` of the source with them.
  if modules=$(nix build "$forge#pkgs.$package.goModules" --no-link --print-out-paths 2>/dev/null); then
    mod_root=$(nix eval --raw "$forge#pkgs.$package.modRoot")
    rm --recursive --force "$work/src/$mod_root/vendor"
    cp --recursive --no-preserve=mode "$modules" "$work/src/$mod_root/vendor"
  fi
  build="cd '$directory' && go build -o '$work/$program' . && USAGE_SPEC='$spec' '$work/$program' $commands"
  ;;
esac

(cd "$work/src" && nix develop "$forge#pkgs.$package" --command bash -euo pipefail -c "$prepare
$build")

cp "$spec" "$output/$program.usage.kdl"
usage generate json --file "$spec" >"$output/$program.usage.json"
echo "Wrote $output/$program.usage.kdl and $output/$program.usage.json" >&2
