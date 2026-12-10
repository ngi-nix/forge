from textwrap import dedent

from forge_lint.lint import lint

GOOD = """
{
  config,
  forge-lib,
  pkgs,
  ...
}:
let
  app = config.apps.example;
  usageSnippets = forge-lib.snippets.usage app;
in
{
  pkgs.example = {
    version = "1.0";
    description = "Example.";
    license = pkgs.lib.licenses.mit;

    source = {
      git = "github:example/example/v1.0";
      hash = "";
    };

    build.builders.standard.enable = true;
  };

  apps.example = {
    displayName = "Example";
    description = "Example app.";
    usage = ''
      ${usageSnippets.run-container}
    '';

    icon = ./icon.svg;

    links.website = "https://example.org";

    ngi.grants = {
      Commons = [ "Example" ];
    };

    programs = {
      packages = [ pkgs.example ];
      runtimes.shell.enable = true;
    };

    services = {
      # Main component
      components.web = {
        process = {
          command = pkgs.example;
          argv = [ "serve" ];
        };

        endpoints.web.port = 8080;
        dependsOn = [ "db" ];
      };

      runtimes = {
        container.enable = true;
        nixos.enable = true;
      };
    };

    test.services.script = ''
      curl localhost:${toString app.parameters.port}
    '';
  };
}
"""


def violations(source: str) -> list[tuple[int, str]]:
    return [(v.line, v.rule) for v in lint(dedent(source).encode())]


def messages(source: str) -> list[str]:
    return [v.message for v in lint(dedent(source).encode())]


def test_good():
    assert lint(GOOD.encode()) == []


def test_order():
    assert messages("""
        {
          apps.example = {
            displayName = "Example";
            description = "Example app.";

            ngi.grants.Commons = [ "Example" ];

            links.website = "https://example.org";
          };
        }
        """) == ["`links.website` should come before `ngi.grants.Commons`"]


def test_header_blank_line():
    assert violations("""
        {
          apps.example = {
            displayName = "Example";

            description = "Example app.";
          };
        }
        """) == [(6, "blank-line")]


def test_body_blank_line():
    assert violations("""
        {
          apps.example = {
            description = "Example app.";
            icon = ./icon.svg;
          };
        }
        """) == [(5, "blank-line")]


def test_nested_blank_lines():
    assert violations("""
        {
          apps.example = {
            services = {
              components.web = {
                process = {
                  command = "web";
                };
                endpoints.web.port = 8080;

                dependsOn = [ "db" ];
              };
            };
          };
        }
        """) == [(9, "blank-line"), (11, "blank-line")]


def test_values_without_rules_not_checked():
    assert violations("""
            {
              apps.example = {
                description = "Example app.";

                ngi.grants = {
                  Commons = [
                    "Example"
                  ];
                  Core = [
                    "Example"
                  ];
                };
              };
            }
            """) == []


def test_comment_belongs_to_binding():
    assert violations("""
            {
              apps.example = {
                description = "Example app.";

                # Icon of the app
                icon = ./icon.svg;
              };
            }
            """) == []


def test_nested_process():
    assert messages("""
        {
          apps.example = {
            services = {
              components.web = {
                process.command = "web";
                process.argv = [ "serve" ];
              };
            };
          };
        }
        """) == ["write `process` as one nested block: `process = { ... };`"]


def test_dotted_components():
    assert messages("""
        {
          apps.example = {
            services = {
              components = {
                web = {
                  process = {
                    command = "web";
                  };
                };
              };
            };
          };
        }
        """) == ["write `components` with dotted paths: `components.<name> = ...;`"]


def test_component_order_in_nested_components():
    # The components keep their rules in a nested `components = { ... };`.
    assert (
        [m for m in messages("""
            {
              apps.example = {
                services = {
                  components = {
                    web = {
                      endpoints.web.port = 8080;

                      process = {
                        command = "web";
                      };
                    };
                  };
                };
              };
            }
            """) if "before" in m]
        == ["`process` should come before `endpoints.web.port`"]
    )


def test_dotted_test():
    assert violations("""
        {
          apps.example = {
            description = "Example app.";

            test = {
              programs.script = "true";
            };
          };
        }
        """) == [(6, "nesting")]


def test_let_order():
    assert violations("""
        { config, forge-lib, ... }:
        let
          usageSnippets = forge-lib.snippets.usage app;
          app = config.apps.example;
        in
        { }
        """) == [(4, "let-order")]


def test_ignore_comment():
    assert violations("""
            {
              apps.example = {
                description = "Example app.";

                # forge-lint: ignore
                services = {
                  runtimes.nixos.enable = true;
                  components.web.process.command = "web";
                };
              };
            }
            """) == []


def test_pkgs_and_apps_blocks_separated():
    assert violations("""
        {
          pkgs.example = {
            version = "1.0";
          };
          apps.example = {
            description = "Example app.";
          };
        }
        """) == [(6, "blank-line")]


def test_ignored_item_keeps_blank_lines_around_it():
    # The blank lines around an ignored multi-line block are not reported.
    assert violations("""
            {
              apps.example = {
                services = {
                  components.web = {
                    endpoints.web.port = 8080;

                    # forge-lint: ignore
                    healthcheck = {
                      enable = true;
                    };

                    dependsOn = [ "db" ];
                  };
                };
              };
            }
            """) == []


def test_examples():
    [violation] = lint(dedent("""
            {
              apps.example = {
                services = {
                  components.web = {
                    process.command = "web";
                    process.argv = [ "serve" ];
                  };
                };
              };
            }
            """).encode())
    assert violation.bad == "process.command = ...;\nprocess.argv = ...;"
    assert violation.good == "process = {\n  command = ...;\n  argv = ...;\n};"


def test_hard_coded_ports():
    assert violations("""
        {
          apps.example = {
            usage = ''
              Open http://localhost:8080 or
              http://localhost:${toString app.parameters.port}.
            '';

            services.components.web.endpoints.web.port = 8080;

            test.services.script = ''
              curl 127.0.0.1:7019
            '';
          };
        }
        """) == [(5, "hard-coded-port"), (12, "hard-coded-port")]


def test_ports_of_programs_not_checked():
    assert violations("""
            {
              apps.example = {
                usage = ''
                  example serve --port 5000 && curl localhost:5000
                '';
              };
            }
            """) == []
