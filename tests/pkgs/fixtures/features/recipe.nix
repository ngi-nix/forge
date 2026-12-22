# Package which uses features of package builds, tested by its
# `test.script`. It is not a real package.
#
# `features` program prints values it got from the build: `greeting` from
# `build.env`, `version` from the package, and `patched` changed by a patch of
# the source. The build also writes `features.json` with `jq`, a build tool
# from `packages.build.host`.
#
# `features` runs its test with the bash runner, `features-nixos` runs the same
# test in a NixOS VM.
{
  lib,
  pkgs,
  ...
}:
let
  features = {
    version = "1.2.3";
    description = "Test package of Forge.";
    homePage = "https://example.org/features";
    license = lib.licenses.mit;
    mainProgram = "features";

    source = {
      path = ./src;
      patches = [ ./patched.patch ];
    };

    build = {
      builders.standard.enable = true;
      env.greeting = "hello from forge";
      phases = {
        build = {
          packages.build.host = [ pkgs.jq ];
          script.main = ''
            substitute features.in features \
              --subst-var greeting \
              --subst-var version
            jq --null-input --arg version "$version" '{ $version }' > features.json
          '';
        };
        check.script.main = ''
          sh features | grep --quiet "greeting=hello from forge"
        '';
        install.script.main = ''
          install -D --mode 755 features $out/bin/features
          install -D --mode 644 features.json $out/share/features/features.json
        '';
      };
    };

    test = {
      packages = [ pkgs.jq ];
      script = ''
        output=$(features)
        grep --quiet "greeting=hello from forge" <<< "$output"
        grep --quiet "version=1.2.3" <<< "$output"
        grep --quiet "patched=yes" <<< "$output"

        # Package files are next to the program in its store path, not in the
        # NixOS system profile.
        package=$(dirname "$(readlink --canonicalize "$(command -v features)")")/..
        jq --exit-status '.version == "1.2.3"' "$package/share/features/features.json"
      '';
    };
  };
in
{
  pkgs = {
    inherit features;
    features-nixos = lib.mkMerge [
      features
      { test.runner = "nixos"; }
    ];
  };
}
