{
  config,
  lib,
  pkgs,
  forge-inputs,
  forge-lib,
  flake-parts-lib,
  self-inputs,
  ...
}:

let
  highlight-js = pkgs.callPackage ./packages/highlight-js.nix { };

  evalForgeModules =
    modules:
    flake-parts-lib.evalFlakeModule {
      inputs = forge-inputs;
    } { imports = modules; };

  forgeOptionsDoc =
    modules:
    pkgs.nixosOptionsDoc {
      warningsAreErrors = false;
      options = lib.removeAttrs (evalForgeModules modules).options [ "_module" ];
      transformOptions =
        opt:
        opt
        // {
          name = lib.removePrefix "perSystem." opt.name;
          declarations = [ ];
          visible = lib.hasPrefix "perSystem.forge." opt.name;
        };
    };

  forgeApps = config.forge.apps;
  forgeOptions = forgeOptionsDoc [
    forge-inputs.self.flakeModules.base
  ];

  # Collect app icons into a derivation
  appIcons = pkgs.runCommand "app-icons" { } ''
    mkdir -p $out
    ${lib.concatStringsSep "\n" (
      map (app: ''
        mkdir -p $out/${app.name}
        ${if app.icon or null != null then "cp ${app.icon} $out/${app.name}/icon.svg" else ""}
      '') (lib.attrValues forgeApps)
    )}
  '';

  # Convert app screenshots to WebP in two sizes:
  # `<n>.webp` for the full view and `<n>-thumb.webp` for the gallery.
  appScreenshots = pkgs.linkFarm "app-screenshots" (
    map (app: {
      name = app.name;
      path = pkgs.symlinkJoin {
        name = "${app.name}-screenshots";
        paths = lib.imap0 (
          index: screenshot:
          pkgs.runCommand "${app.name}-screenshot-${toString index}"
            {
              nativeBuildInputs = [ pkgs.imagemagick ];
            }
            ''
              mkdir -p $out
              # `[0]` selects the first frame of an animated image.
              magick '${screenshot.file}[0]' -resize '1600x>' -quality 85 $out/${toString index}.webp
              magick '${screenshot.file}[0]' -resize '752x>' -quality 80 $out/${toString index}-thumb.webp
            ''
        ) app.screenshots;
      };
    }) (lib.filter (app: app.screenshots != [ ]) (lib.attrValues forgeApps))
  );

  # Collect the WASI programs of the browser runtimes into a derivation
  appWasm = pkgs.runCommand "app-wasm" { } ''
    mkdir -p $out
    ${lib.concatMapStringsSep "\n" (
      app:
      let
        browser = app.programs.runtimes.browser;
      in
      lib.optionalString (!app.broken && browser.enable && browser.wasmPackage != null) ''
        install -D -m 444 \
          ${browser.wasmPackage}/bin/${browser.wasmProgram}.wasm \
          $out/${app.name}/${browser.wasmProgram}.wasm
        ${lib.concatStrings (
          lib.mapAttrsToList (name: file: ''
            install -D -m 444 ${file} $out/${app.name}/files/${lib.escapeShellArg name}
          '') browser.files
        )}
      ''
    ) (lib.attrValues forgeApps)}
  '';

  forgeConfig = config.forge;

  _forge = {
    screenshots = appScreenshots;

    config = pkgs.writeTextFile {
      name = "forge-config.json";
      text = lib.toJSON (forge-lib.scrubNixContext forgeConfig);
    };

    options = pkgs.runCommand "options.json" { } ''
      cp ${forgeOptions.optionsJSON}/share/doc/nixos/options.json $out
    '';

    ui = pkgs.callPackage ../ui/package.nix {
      inherit (config.packages) _forge;
      inherit appIcons appScreenshots appWasm;
      buildElmApplication =
        let
          elm2nix = pkgs.callPackage ./packages/elm2nix.nix { inherit forge-inputs; };
          elm2nixLib = forge-inputs.elm2nix.lib.elm2nix pkgs;
          generateRegistryDat = pkgs.callPackage "${forge-inputs.elm2nix}/nix/generate-registry-dat.nix" {
            inherit elm2nix;
          };
        in
        elm2nixLib.buildElmApplication.override {
          inherit generateRegistryDat;
        };
      inherit highlight-js;
    };

    ui-dev = pkgs.callPackage ./packages/ui-dev.nix {
      inherit (config.packages) _forge;
      inherit highlight-js;
    };

    docs = pkgs.callPackage ./packages/docs.nix { };

    report =
      let
        reports = import ../maintainers/mk-report.nix { inherit forgeApps pkgs lib; };
      in
      pkgs.writeShellApplication {
        name = "report-packaging";
        passthru = reports;
        text = ''
          cat <<EOF
          To generate a packaging report, use:

          \`\`\`
          nix run .#_forge.report.all      # all grants
          nix run .#_forge.report.<GRANT>  # single grant
          \`\`\`

          Available grants:
          ${lib.concatMapStringsSep "\n" (g: "- " + g) [
            "Commons"
            "Core"
            "Entrust"
            "Review"
          ]}
          EOF
        '';
      };

    announcement = pkgs.writeShellApplication {
      name = "announce-projects";
      passthru = import ../maintainers/mk-announcement.nix { inherit forgeApps pkgs lib; };
      text = ''
        cat <<EOF
        To generate project announcement, use:

        \`\`\`
        nix run .#_forge.announcement.<APP_NAME>
        \`\`\`

        Available apps:
        ${lib.concatMapStringsSep "\n" (app: "- " + app.name) (lib.attrValues forgeApps)}
        EOF
      '';
    };
  };
  packagesWithNamespace = pkgs.callPackage (forge-lib.flakePackagesWithNamespace {
    namespace = "_forge";
    derivations = _forge;
  }) { };

  # Run, build, evaluate or enter a shell of an app of this flake with its parameters set
  # (`nix run .#forge -- run <app>.<output> --set <name>=<value>`).
  forgeCli = pkgs.callPackage ./packages/forge-cli {
    flake = self-inputs.self;
    forge = forge-inputs.self;
  };
in
{
  packages = lib.mkMerge [
    (lib.mkIf config.forge.enable packagesWithNamespace.packages)
    { forge = forgeCli; }
  ];
}
