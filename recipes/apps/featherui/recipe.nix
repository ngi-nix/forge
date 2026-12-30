{
  config,
  forge-lib,
  pkgs,
  ...
}:

let
  app = config.apps.featherui;
  usageSnippets = forge-lib.snippets.usage app;
in
{
  apps.featherui = {
    displayName = "FeatherUI";
    description = "Reactive data-driven GPU UI framework in Rust, showcased with interactive examples.";
    longDescription = ''
      Feather is a reactive data-driven UI library for Rust (with Lua bindings)
      that tracks UI state using persistent data structures and renders only
      changed regions via wgpu shaders. Because FeatherUI is primarily an
      embeddable UI framework library rather than a single standalone application,
      this recipe bundles its interactive example showcases.
    '';
    categories = with forge-lib.categories; [
      Development
      Graphics
    ];
    icon = ./icon.svg;
    usage = ''
      FeatherUI is a Rust UI library (`feather-ui`), not a standalone application.
      This environment bundles its interactive GPU example showcases (requires a
      Wayland or X11 display with Vulkan/OpenGL support).

      First, ${usageSnippets.run-shell}.

      Then launch any of the example applications:

      - `basic-rs` — core widgets, buttons, sliders, and layout demo
      - `calculator-rs` — interactive calculator app
      - `basic-lua` / `clock-lua` — Lua-scripted reactive UI & clock demos
      - `graph-rs` — node-graph / canvas demo
      - `grid-rs` / `list-rs` — grid and scrollable list layouts
      - `image-rs` — PNG, SVG, and JPEG XL (`dice.jxl`) image rendering demo
      - `paragraph-rs` / `textbox-rs` — rich text and text input demos

      For example:

      ```bash
      basic-rs
      ```

      ${usageSnippets.see-docs}
    '';

    links = {
      source = "https://github.com/Fundament-Institute/feather-ui";
      website = "https://github.com/Fundament-Institute/feather-ui";
    };

    ngi.grants = {
      Core = [
        "FeatherUI"
      ];
    };

    programs = {
      mainPackage = pkgs.featherui;
      packages = [
        pkgs.featherui
      ];
      runtimes.shell.enable = true;
      runtimes.program.enable = true;
    };

    test.programs.script = ''
      for bin in basic-rs basic-lua clock-lua graph-rs grid-rs image-rs list-rs paragraph-rs textbox-rs calculator-rs; do
        command -v "$bin" > /dev/null
      done
    '';
  };
}
