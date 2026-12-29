{
  config,
  forge-lib,
  pkgs,
  ...
}:

let
  app = config.apps.novywave;
  usageSnippets = forge-lib.snippets.usage app;
in

{
  pkgs.novywave = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.novywave;
    };
  };

  apps.novywave = {
    displayName = "NovyWave";
    description = "Waveform viewer for VCD, FST, and GHW files.";
    categories = with forge-lib.categories; [
      Development
      Electronics
    ];
    longDescription = ''
      NovyWave is an open-source waveform viewer for digital hardware development.
      It reads VCD, FST, and GHW files and supports multi-file comparison, analog signals, signal groups, markers, and WebAssembly plugins.
    '';

    data = {
      simple = ./simple.vcd;
    };

    usage = ''
      We will load a small VCD (Value Change Dump) waveform file and inspect its signals.

      First, expand the following block and download the file:

      ````markdown file ${app.data.simple.name}
      ${app.data.simple}
      ````

      Next, ${usageSnippets.run-program}.

      NovyWave saves loaded files, selected signals, markers, and timeline position only inside a workspace, so changes made without one are lost when you close the app.
      Click "Open Workspace..." in the header, select the checkbox next to the folder you want to use in the directory tree, and click "Open".
      NovyWave creates a `.novywave` file in that folder to store the workspace state.

      ##### Load a waveform

      Click "Load Files" in the "Files & Scopes" panel.
      In the file picker, select the checkbox next to `${app.data.simple.name}` and click the load button.
      The file will then appear in the panel's tree.

      Expand the file entry, expand `simple_tb`, and select the checkbox next to the scope `s`.
      The "Variables" panel lists the `A` and `B` signals for that scope.
      Click `A` and `B` to add both signals to "Selected Variables".
      The waveform view shows both 4-bit signals over the simulation.

      ##### Inspect signal values

      Click on the timeline to place the cursor.
      The value box next to each signal shows its value at the cursor position, along with the current number format.
      Open the format dropdown and choose "Bin", "Hex", or "UInt" to change how the value is displayed.

      ##### Navigate the timeline

      Use these keys to navigate the timeline and place markers:

      - `R` resets the view to the full simulation.
      - `W` and `S` zoom in and out, while `A` and `D` pan left and right.
      - `Q` and `E` move the cursor left and right, and `Shift+Q` and `Shift+E` jump to the previous and next transition.
      - `M` creates a named marker at the cursor position, and `1` through `9` jump to the markers.

      ##### Save your workspace

      NovyWave automatically saves the loaded files, selected signals, markers, cursor position, and panel sizes to the workspace's `.novywave` file.
      Close and reopen NovyWave to restore the same view.

      ${usageSnippets.see-docs}
    '';

    links = {
      website = "https://novywave.pages.dev/";
      source = "https://github.com/NovyWave/NovyWave";
      docs = "https://novywave.pages.dev/";
    };

    ngi.grants = {
      Core = [
        "NovyWave"
      ];
    };

    programs = {
      mainPackage = pkgs.novywave;
      packages = [ pkgs.novywave ];

      runtimes.program.enable = true;
    };

    test.programs = {
      packages = with pkgs; [
        curl
        writableTmpDirAsHomeHook
        xvfb-run
      ];
      script = ''
        mkdir -p workspace "$HOME/.config/novywave"
        cp ${app.data.simple.path} "workspace/${app.data.simple.name}"

        cat > workspace/.novywave <<EOF
        [workspace]
        opened_files = ["${app.data.simple.name}"]
        EOF

        cat > "$HOME/.config/novywave/.novywave_global" <<EOF
        [global.workspace_history]
        last_selected = "$(pwd)/workspace"
        EOF

        NOVYWAVE_DESKTOP_TEST_PORT=19226 xvfb-run -a novywave >novywave.log 2>&1 &
        NOVYWAVE_PID=$!
        trap 'kill "$NOVYWAVE_PID" 2>/dev/null || true' EXIT

        curl --fail --silent --retry 30 --retry-delay 1 --retry-connrefused \
          --output health.json http://127.0.0.1:19226/health

        cat novywave.log
        grep -q '"windowFound":true' health.json

        for _ in $(seq 1 60); do
          curl --fail --silent --output loaded.json \
            http://127.0.0.1:19226/state/loaded-files || true
          if grep -q '"filename":"${app.data.simple.name}"' loaded.json 2>/dev/null \
            && grep -q '"status":"Loaded' loaded.json 2>/dev/null; then
            break
          fi
          sleep 1
        done

        cat loaded.json
        grep -q '"filename":"${app.data.simple.name}"' loaded.json
        grep -q '"status":"Loaded' loaded.json
      '';
    };
  };
}
