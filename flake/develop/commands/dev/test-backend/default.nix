{
  writeShellApplication,
  ...
}:
writeShellApplication {
  name = "test-backend";
  text = ''
    tests=(eval features deployment)

    if [ "''${1:-}" = "-h" ] || [ "''${1:-}" = "--help" ]; then
      echo "Usage: test-backend [TEST...] [-- NIX-BUILD-ARGS...]"
      echo
      echo "Run Forge tests (flake checks from tests/ directory)."
      echo "Tests: ''${tests[*]} (default: all)."
      exit 0
    fi

    selected=()
    while [ $# -gt 0 ] && [ "$1" != "--" ]; do
      case " ''${tests[*]} " in
        *" $1 "*) selected+=("$1") ;;
        *)
          echo "Unknown test: $1 (tests: ''${tests[*]})" >&2
          exit 1
          ;;
      esac
      shift
    done
    [ "''${1:-}" = "--" ] && shift
    [ ''${#selected[@]} -eq 0 ] && selected=("''${tests[@]}")

    system=$(nix eval --impure --raw --expr builtins.currentSystem)

    nix build --no-link --print-build-logs \
      "''${selected[@]/#/.#checks.$system.tests-}" "$@"
  '';
  meta.description = "run backend (Forge) tests";
}
