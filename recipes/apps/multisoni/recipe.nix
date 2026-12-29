{
  config,
  forge-lib,
  pkgs,
  ...
}:

let
  app = config.apps.multisoni;
  usageSnippets = forge-lib.snippets.usage app;

  doremiWav = pkgs.runCommand "doremi.wav" { nativeBuildInputs = [ pkgs.ffmpeg-headless ]; } ''
    ffmpeg -y \
      -f lavfi -i "sine=frequency=261.63:duration=0.6" \
      -f lavfi -i "sine=frequency=293.66:duration=0.6" \
      -f lavfi -i "sine=frequency=329.63:duration=0.6" \
      -f lavfi -i "sine=frequency=349.23:duration=0.6" \
      -f lavfi -i "sine=frequency=392.00:duration=0.6" \
      -f lavfi -i "sine=frequency=440.00:duration=0.6" \
      -f lavfi -i "sine=frequency=493.88:duration=0.6" \
      -f lavfi -i "sine=frequency=523.25:duration=0.8" \
      -filter_complex "\
        [0:a]afade=t=in:st=0:d=0.04,afade=t=out:st=0.52:d=0.08[n0]; \
        [1:a]afade=t=in:st=0:d=0.04,afade=t=out:st=0.52:d=0.08[n1]; \
        [2:a]afade=t=in:st=0:d=0.04,afade=t=out:st=0.52:d=0.08[n2]; \
        [3:a]afade=t=in:st=0:d=0.04,afade=t=out:st=0.52:d=0.08[n3]; \
        [4:a]afade=t=in:st=0:d=0.04,afade=t=out:st=0.52:d=0.08[n4]; \
        [5:a]afade=t=in:st=0:d=0.04,afade=t=out:st=0.52:d=0.08[n5]; \
        [6:a]afade=t=in:st=0:d=0.04,afade=t=out:st=0.52:d=0.08[n6]; \
        [7:a]afade=t=in:st=0:d=0.04,afade=t=out:st=0.65:d=0.15[n7]; \
        [n0][n1][n2][n3][n4][n5][n6][n7]concat=n=8:v=0:a=1,volume=0.2" \
      -c:a pcm_s16le -ar 44100 -ac 1 "$out"
  '';

  doremiSample = pkgs.runCommand "multisoni-sample" { } ''
    mkdir -p "$out/share/multisoni"
    cp -L ${doremiWav} "$out/share/multisoni/doremi.wav"
  '';
in

{
  apps.multisoni = {
    displayName = "MultiSoni";
    description = "Modern and efficient real-time audio playback engine.";
    longDescription = ''
      MultiSoni is primarily a C++ audio engine library designed to be embedded
      into games, VR applications, and real-time audio software to manage
      sources, mixing graphs, effects patching, and multichannel rendering.
    '';
    categories = with forge-lib.categories; [
      Audio
      Development
    ];
    usage = ''
      MultiSoni is an embeddable C++ audio engine library (`#include <multisoni/audioEngine.h>`),
      not a full end-user audio application. The bundled `multisoni_cmd` and
      `multisoni_ui` executables are thin developer demos around the engine API.

      First, ${usageSnippets.run-shell}.

      > [!NOTE]
      > Both demo binaries allocate a fixed 2 MiB asset buffer by default, so keep
      > `.wav` files under ~2 MiB (e.g. under 20 seconds for 44.1 kHz mono
      > 16-bit PCM). New sources also start with gain `0.0` (muted) until you
      > raise gain above `0.1`.

      #### Command-line demo (`multisoni_cmd`)

      Run `multisoni_cmd` with a `.wav` file (for example, the 5-second
      `doremi.wav` provided by this shell environment):

      ```bash
      multisoni_cmd ${app.data.doremi.path}
      ```

      At the prompt, enter single-token commands (no space after the letter):

      - `g1.0` — set gain to `1.0` on all sources (required to hear audio)
      - `p0` — toggle play/pause for source `0` (`p1` for source `1`, etc.)
      - `q` — print current gain values
      - `o` — quit

      To play the sample non-interactively:

      ```bash
      (echo g1.0; sleep 5.5; echo o) | multisoni_cmd ${app.data.doremi.path}
      ```

      #### Vulkan / ImGui demo (`multisoni_ui`)

      Copy a `.wav` file into your current directory and launch `multisoni_ui`:

      ```bash
      cp ${app.data.doremi.path} doremi.wav
      multisoni_ui
      ```

      `multisoni_ui` exposes raw engine commands. Double-click items in the
      top-left command list in order:

      1. Select a `.wav` file under **Audio files**.
      2. **Double-click `createAsset`** to load it (an asset ID appears below).
      3. **Double-click `createEntity`** to create a spatial entity (a dot appears in the 2D **Entity** pad on the right).
      4. Click the asset ID, then **double-click `createSource`** (and optionally **double-click `attachToEntity`** to move the source with the **Entity** pad).
      5. On the right panel, drag **`property`** (gain) above `0.100` (e.g. `1.000`) and set **`PlayState`** to **`1`** (`0` = Pause, `1` = Play, `2` = Stop).

      ${usageSnippets.see-docs}

      For developer docs, see https://codeberg.org/MultiSoni/multisoni/src/branch/master/doc/code_documentation.md.
    '';

    links = {
      docs = "https://codeberg.org/MultiSoni/multisoni/src/branch/master/doc/non_code_documentation.md";
      source = "https://codeberg.org/MultiSoni/multisoni";
    };

    ngi.grants = {
      Core = [
        "multisoni"
      ];
    };

    programs = {
      mainPackage = pkgs.multisoni;
      packages = [
        pkgs.multisoni
        doremiSample
      ];
      runtimes.program.enable = true;
      runtimes.shell.enable = true;
    };

    data = {
      doremi = {
        value = "";
        path = "${doremiSample}/share/multisoni/doremi.wav";
      };
    };

    test.programs.script = ''
      command -v multisoni_cmd
      command -v multisoni_ui
      test -s ${app.data.doremi.path}
    '';
  };
}
