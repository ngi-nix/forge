{
  writeShellApplication,
  ...
}:
writeShellApplication {
  name = "test-backend";
  text = ''
    tests=(apps-eval apps-features apps-deployment pkgs-eval pkgs-features pkgs-features-nixos)

    if [ "''${1:-}" = "-h" ] || [ "''${1:-}" = "--help" ]; then
      echo "Usage: test-backend [TEST|GROUP...] [-- NIX-BUILD-ARGS...]"
      echo
      echo "Run Forge tests (flake checks from tests/ directory)."
      echo "Tests: ''${tests[*]} (default: all)."
      echo "Groups: apps, pkgs (all tests of the group)."
      exit 0
    fi

    selected=()
    while [ $# -gt 0 ] && [ "$1" != "--" ]; do
      case " ''${tests[*]} " in
        *" $1 "*) selected+=("$1") ;;
        *" $1-"*)
          for test in "''${tests[@]}"; do
            [[ "$test" == "$1"-* ]] && selected+=("$test")
          done
          ;;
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
