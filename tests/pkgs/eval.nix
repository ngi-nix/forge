# Evaluation tests of package configuration: assertions, warnings, option
# types, sources, builders, test runners, unfree packages and flake outputs.
# No package is built.
#
# All packages are evaluated in one Forge instance. `good` is valid. Each wrong
# package is `base` with one thing changed, and is named after what is wrong
# with it. Unfree packages are evaluated in other instances, which import
# Nixpkgs with unfree packages allowed or not.
{
  lib,
  pkgs,
  testLib,
}:
let
  # Valid package, base of all other packages.
  base = {
    description = "Good package.";
    homePage = "https://example.org/good";
    license = lib.licenses.mit;
    mainProgram = "good";
    source.path = pkgs.emptyDirectory;
    build.builders.standard.enable = true;
  };

  # Wrong packages which must fail exactly one assertion, identified by its id.
  failingAssertions = {
    no-source = {
      config.source.path = lib.mkForce null;
      id = "source.missing";
    };
    two-builders = {
      config.build.builders.python.enable = true;
      id = "build.builders.clashing";
    };
    no-builder = {
      config.build.builders.standard.enable = lib.mkForce false;
      id = "build.builders.none";
    };
  };

  # Packages which must have exactly one warning, with a part of its message.
  activeWarnings = {
    empty-hash = {
      config.source = {
        path = lib.mkForce null;
        url = "https://example.org/good.tar.gz";
      };
      message = "source.hash is empty";
    };
    empty-license = {
      config.license = lib.mkForce [ ];
      message = "license is empty";
    };
  };

  # Wrong packages which must fail on the type of an option.
  #
  # A case is the `option` name and its wrong `value`, or its `config` and
  # `read` which returns the checked value. An option name which does not
  # exist stops the check, instead of passing the test.
  failingTypes = {
    description-without-dot = {
      option = "description";
      value = "No dot";
    };
    long-description = {
      option = "description";
      value = lib.strings.replicate 120 "a" + ".";
    };
    long-long-description = {
      option = "longDescription";
      value = lib.strings.replicate 421 "a";
    };
    home-page-without-scheme = {
      option = "homePage";
      value = "example.org";
    };
    git-source-without-forge = {
      option = "source.git";
      value = "owner/repo/v1";
    };
    url-source-without-scheme = {
      option = "source.url";
      value = "example.org/good.tar.gz";
    };
    maintainer-without-name = {
      option = "maintainers";
      value = [ { github = "nobody"; } ];
    };
  };

  typeCases = lib.mapAttrs (
    _: case:
    let
      path = lib.splitString "." case.option;
    in
    {
      config = lib.setAttrByPath path case.value;
      read = lib.getAttrFromPath path;
    }
  ) failingTypes;

  # Sources of each type, without `source.path` of `base`.
  source = config: {
    source = {
      path = lib.mkForce null;
    }
    // config;
  };
  sources = {
    source-github = source { git = "github:owner/repo/v1"; };
    source-forgejo = source { git = "forgejo:git.example.org/owner/repo/v1"; };
    source-git = source { git = "git:https://git.example.org/repo?tag=v1"; };
    source-url = source { url = "https://example.org/good.tar.gz"; };
  };

  # Each builder with its minimal configuration.
  builderNames = [
    "beam"
    "go"
    "identity"
    "npm"
    "ocaml"
    "pnpm"
    "python"
    "rust"
    "standard"
  ];
  builders = lib.listToAttrs (
    map (
      name:
      lib.nameValuePair "builder-${name}" {
        # Builder of `base` is disabled.
        build.builders =
          lib.optionalAttrs (name != "standard") { standard.enable = lib.mkForce false; }
          // {
            ${name} = {
              enable = true;
            }
            // lib.optionalAttrs (name == "identity") { derivation = pkgs.hello; };
          };
      }
    ) builderNames
  );

  forge = testLib.evalForge (
    { pkgs, ... }:
    {
      pkgs = {
        good = base;
        disabled = lib.mkMerge [
          base
          { enable = false; }
        ];
        broken = lib.mkMerge [
          base
          { broken = true; }
        ];
        test-broken = lib.mkMerge [
          base
          { test.broken = true; }
        ];
        test-nixos = lib.mkMerge [
          base
          { test.runner = "nixos"; }
        ];
        test-no-sandbox = lib.mkMerge [
          base
          {
            test = {
              runner = "nixos";
              sandbox = false;
            };
          }
        ];
        # Wrong name: only letters, numbers and hyphens are allowed.
        bad_name = base;
      }
      // lib.mapAttrs (
        _: case:
        lib.mkMerge [
          base
          case.config
        ]
      ) (failingAssertions // activeWarnings // typeCases)
      // lib.mapAttrs (
        _: config:
        lib.mkMerge [
          base
          config
        ]
      ) (sources // builders)
      // {
        # npm package without vendored dependencies in its SBOM.
        builder-npm-without-vendored-sbom = lib.mkMerge [
          base
          builders.builder-npm
          { build.builders.npm.vendoredSbom = false; }
        ];
      };

      # Package of Forge, used by an app recipe.
      apps.uses-good = {
        programs = {
          mainPackage = pkgs.good;
          runtimes.program.enable = true;
        };
      };
    }
  );

  # Forge which imports Nixpkgs itself, with unfree packages allowed or not.
  # `unfree-forge` is marked unfree in Forge, `unfree-nixpkgs` depends on an
  # unfree package of Nixpkgs, `free` is not unfree.
  unfreeForge =
    allowUnfree:
    testLib.evalForgeWithNixpkgs (
      { pkgs, ... }:
      {
        inherit allowUnfree;
        pkgs = {
          free = base;
          unfree-forge = lib.mkMerge [
            base
            { unfree = true; }
          ];
          unfree-nixpkgs = lib.mkMerge [
            base
            { build.phases.build.packages.build.host = [ pkgs.unrar ]; }
          ];
        };
      }
    );
  denied = unfreeForge false;
  allowed = unfreeForge true;

  unfreePackages = outputs: {
    forge = outputs."pkgs.unfree-forge";
    nixpkgs = outputs."pkgs.unfree-nixpkgs";
  };

  # Whether unfree packages of flake `outputs` evaluate, and are not replaced
  # by unfree warning.
  unfreeEvaluates =
    outputs:
    lib.mapAttrs (_: package: !fails package.drvPath && package.name != "empty-file") (
      unfreePackages outputs
    );

  packages = forge.config.forge.pkgs;
  package = name: forge.packages."pkgs.${name}";
  derivation = name: packages.${name}.result.derivation;

  failedIds = items: map (a: a.id) (lib.filter (a: !a.condition) items);
  active = items: map (w: w.message) (lib.filter (w: w.condition) items);

  # `id` if it is the only id of `ids`, otherwise all ids, to show them in the
  # test failure.
  onlyId = id: ids: if ids == [ id ] then id else ids;

  # `message` if it is a part of the only message of `messages`, otherwise all
  # messages, to show them in the test failure.
  only =
    message: messages:
    if lib.length messages == 1 && lib.hasInfix message (lib.head messages) then message else messages;

  fails = value: !(builtins.tryEval (lib.deepSeq value value)).success;

  # Whether NixOS test of a package runs without Nix sandbox.
  noChroot = name: (package name).test.config.rawTestDerivation.__noChroot or false;

  sourceOf =
    name:
    lib.filterAttrs (
      attr: _:
      lib.elem attr [
        "owner"
        "repo"
        "rev"
        "tag"
        "url"
      ]
    ) (derivation name).src;
in
testLib.mkEvalCheck "forge-tests-pkgs-eval" (
  lib.runTests (
    # Assertions
    {
      testGoodPackageHasNoFailedAssertions = {
        expr = failedIds packages.good.assertions;
        expected = [ ];
      };
      testWrongPackageFailsToEvaluate = {
        expr = fails (package "no-source").drvPath;
        expected = true;
      };
    }
    // lib.mapAttrs' (
      name: case:
      lib.nameValuePair "testAssertion-${name}" {
        expr = onlyId case.id (failedIds packages.${name}.assertions);
        expected = case.id;
      }
    ) failingAssertions

    # Warnings
    // {
      testGoodPackageHasNoWarnings = {
        expr = active packages.good.warnings;
        expected = [ ];
      };
    }
    // lib.mapAttrs' (
      name: case:
      lib.nameValuePair "testWarning-${name}" {
        expr = only case.message (active packages.${name}.warnings);
        expected = case.message;
      }
    ) activeWarnings

    # Option types
    // {
      testType-name = {
        expr = {
          wrong = fails packages.bad_name.pname;
          good = fails packages.good.pname;
        };
        expected = {
          wrong = true;
          good = false;
        };
      };
    }
    // lib.mapAttrs' (
      name: case:
      lib.nameValuePair "testType-${name}" {
        expr = {
          wrong = fails (case.read packages.${name});
          good = fails (case.read packages.good);
        };
        expected = {
          wrong = true;
          good = false;
        };
      }
    ) typeCases

    # Sources
    // {
      testSourcePath = {
        expr = (derivation "good").src == pkgs.emptyDirectory;
        expected = true;
      };
      testSourceGithub = {
        expr = sourceOf "source-github";
        expected = {
          owner = "owner";
          repo = "repo";
          rev = "v1";
          tag = null;
          url = "https://github.com/owner/repo/archive/v1.tar.gz";
        };
      };
      testSourceForgejo = {
        expr = sourceOf "source-forgejo";
        expected = {
          owner = "owner";
          repo = "repo";
          rev = "v1";
          tag = null;
          url = "https://git.example.org/owner/repo/archive/v1.tar.gz";
        };
      };
      testSourceGit = {
        expr = sourceOf "source-git";
        expected = {
          rev = "refs/tags/v1";
          tag = "v1";
          url = "https://git.example.org/repo";
        };
      };
      testSourceUrl = {
        expr = sourceOf "source-url";
        expected.url = "https://example.org/good.tar.gz";
      };
    }

    # Builders
    // {
      testBuildersEvaluate = {
        expr = lib.filter (name: fails (package "builder-${name}").drvPath) builderNames;
        expected = [ ];
      };
      # Builders which add vendored dependencies to the SBOM. pnpm does it only
      # from pnpm 11, but the default is pnpm 10.
      testBuildersWithVendoredSbom = {
        expr = lib.filter (name: (package name) ? bombonVendoredSbom) (
          map (name: "builder-${name}") builderNames ++ [ "builder-npm-without-vendored-sbom" ]
        );
        expected = [
          "builder-go"
          "builder-npm"
          "builder-rust"
        ];
      };
      # SBOM of each package.
      testBuildersHaveSbom = {
        expr = lib.filter (
          name:
          let
            drv = package "builder-${name}";
          in
          fails drv.sbom.drvPath || drv.sbom.name != "${drv.name}.cdx.json"
        ) builderNames;
        expected = [ ];
      };
    }

    # Test runners
    // {
      testBashRunner = {
        expr = lib.hasPrefix "good-test" (package "good").test.name;
        expected = true;
      };
      testNixosRunner = {
        expr = (package "test-nixos").test.name;
        expected = "vm-test-run-test-nixos-test";
      };
      testSandbox = {
        expr = {
          sandbox = noChroot "test-nixos";
          no-sandbox = noChroot "test-no-sandbox";
        };
        expected = {
          sandbox = false;
          no-sandbox = true;
        };
      };
      testBrokenTestIsLeftOut = {
        expr = (package "test-broken") ? test;
        expected = false;
      };
    }

    # Flake outputs
    // {
      testOutputsOfEnabledPackages = {
        expr = lib.genAttrs [ "good" "disabled" "broken" ] (name: forge.packages ? "pkgs.${name}");
        expected = {
          good = true;
          disabled = false;
          broken = false;
        };
      };
      testPassthru = {
        expr = {
          inherit (package "good") forge;
          env = (package "good") ? env;
          test = (package "good") ? test;
        };
        expected = {
          forge = {
            recipeType = "pkgs";
            broken = false;
            unfree = false;
          };
          env = true;
          test = true;
        };
      };
      testMeta = {
        expr = {
          inherit ((package "good").meta)
            description
            homepage
            license
            mainProgram
            ;
        };
        expected = {
          description = "Good package.";
          homepage = "https://example.org/good";
          license = lib.licenses.mit;
          mainProgram = "good";
        };
      };
      testPackageIsAvailableToRecipes = {
        expr = forge.config.forge.apps.uses-good.programs.mainPackage.drvPath == (package "good").drvPath;
        expected = true;
      };
    }

    # Unfree packages
    // {
      testUnfreeWithoutAllowUnfree = {
        expr = unfreeEvaluates denied.packages;
        expected = {
          forge = false;
          nixpkgs = false;
        };
      };
      testUnfreeWithAllowUnfree = {
        expr = unfreeEvaluates allowed.packages;
        expected = {
          forge = true;
          nixpkgs = true;
        };
      };
      testUnfreeIsReplacedByWarning = {
        expr = (unfreePackages denied.packages).forge.name;
        expected = "empty-file";
      };
      testUnfreeOutputs = {
        expr = unfreeEvaluates denied.unfree;
        expected = {
          forge = true;
          nixpkgs = true;
        };
      };
      testUnfreeOutputsWithAllowUnfree = {
        expr = lib.mapAttrs (_: package: package.drvPath) (unfreePackages allowed.unfree);
        expected = lib.mapAttrs (_: package: package.drvPath) (unfreePackages allowed.packages);
      };
      testFreeUnfreeOutputsAreSame = {
        expr = denied.unfree."pkgs.free".drvPath;
        expected = denied.packages."pkgs.free".drvPath;
      };
    }
  )
)
