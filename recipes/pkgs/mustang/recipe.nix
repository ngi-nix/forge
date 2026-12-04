{
  pkgs,
  config,
  lib,
  ...
}:
let
  recipe = config.pkgs.mustang;

  # Chromium -- and so Electron -- has no CPU entry for every target the forge
  # is asked about ("no chromium Rosetta Stone entry for cpu: riscv64"). Probing
  # it here would make this module impossible to *evaluate* on such a target, so
  # probe it inside `tryEval` and keep every use of `electron` behind
  # `lib.optionalString`: interpolating it into a `types.lines` option forces it
  # while the option is merged, before anything could be guarded downstream.
  electronAvailable = builtins.tryEval (pkgs.electron.drvPath != "");
  electronic = electronAvailable.success && electronAvailable.value;
  electron = pkgs.electron;
in
{
  pkgs.mustang = {
    version = "0.9.42";
    description = "Full-featured desktop email, chat, video conference, calendar and contacts client.";
    homePage = "https://www.mustang.im";
    mainProgram = "mustang";
    license = lib.licenses.eupl12;
    broken = !electronic;

    source = {
      git = "github:mustang-im/mustang/v${recipe.version}";
      hash = "sha256-6/+ebcr9MkyUrc3WUHHQQLG02xgNOae/vMea8V6RzwY=";
    };

    build.builders.standard = {
      enable = true;
      packages.build = with pkgs; [
        yarn
        nodejs_24
        fixup-yarn-lock
        writableTmpDirAsHomeHook # for yarn cache
        python3 # for node-gyp
        makeWrapper
        copyDesktopItems
        perl # for mustang-brand.sh
      ];
    };

    build.phases = {
      patch.script.post = ''
        (cd app/build && sh mustang-brand.sh);

        cp ${./yarn.lock} "$PWD/yarn.lock"
        chmod u+rw "$PWD/yarn.lock"
        fixup-yarn-lock "$PWD/yarn.lock"

        for d in app desktop desktop/backend lib; do
          ln -sf "$PWD/yarn.lock" "$d/yarn.lock"
        done
      '';

      build.script.main = ''
        yarn config set yarn-offline-mirror "${recipe.build.extraAttrs.yarnDeps}"

        for d in app desktop desktop/backend lib; do
          (cd "$d" && yarn install --offline --frozen-lockfile --ignore-engines --ignore-scripts)
          patchShebangs "$d/node_modules"
        done

        ${lib.optionalString electronic ''
          # V2 versions are deprecated and renamed to original methods in electron45
          substituteInPlace desktop/node_modules/better-sqlite3/src/util/macros.cpp \
            --replace-fail 'HolderV2()' 'Holder()' \
            --replace-fail 'GetPrototypeV2()' 'GetPrototype()'

          pushd desktop

          export npm_config_nodedir="${electron.headers}"
          npx electron-rebuild \
            --version "${electron.version}" \
            --build-from-source \
            --force

          # electron-vite peaks at ~4.5 GB of ram, increase node's default 4 GB heap limit to prevent OOM.
          export NODE_OPTIONS="--max-old-space-size=8192"
          npx electron-vite build

          npx electron-builder \
            --linux dir \
            -c.asar=true \
            -c.npmRebuild=false \
            -c.electronDist="${electron.dist}" \
            -c.electronVersion="${electron.version}"

          popd
        ''}
      '';

      install.script.main = ''
        mkdir -p $out/opt/mustang
        cp -a desktop/dist/linux-unpacked/resources/ $out/opt/mustang/
        ${lib.optionalString electronic ''
          makeWrapper "${lib.getExe electron}" "$out/bin/mustang" \
            --inherit-argv0 \
            --set ELECTRON_FORCE_IS_PACKAGED 1 \
            --add-flags "$out/opt/mustang/resources/app.asar"
        ''}

        install -Dm644 desktop/build/icon.svg "$out/share/icons/hicolor/scalable/apps/mustang.svg"

        copyDesktopItems
      '';
    };

    build.extraAttrs = {
      # None of app/, desktop/, desktop/backend/, lib/ ship a yarn.lock
      # upstream.
      # yarn.lock file is generated via a synthetic root package.json:
      #
      # {
      #   "name": "mustang-synthetic-root",
      #   "private": true,
      #   "workspaces": [
      #     "app",
      #     "desktop",
      #     "desktop/backend",
      #     "lib"
      #   ],
      #   "resolutions": {
      #     "vite": "^7.3.1",
      #     "compute-scroll-into-view": "~3.1.1"
      #   }
      # }
      #
      # to get a single merged lockfile / fetchYarnDeps cache instead of one
      # per subdir.
      #
      # How to update yarn.lock file:
      #
      # nix develop .#pkgs.mustang.env
      # cp -r --no-preserve=mode,ownership /nix/store/<hash>-source src
      # yarn install --mode=update-lockfile --ignore-scripts
      # cp yarn.lock ../recipes/pkgs/mustang/yarn.lock
      yarnDeps = pkgs.fetchYarnDeps {
        yarnLock = ./yarn.lock;
        hash = "sha256-G2UY3GCFsygOGthIbyyjD1n/bscTFJKGm6kDgb9WxWg=";
      };

      desktopItems = [
        (pkgs.makeDesktopItem {
          name = "mustang";
          desktopName = "Mustang";
          exec = "mustang %U";
          type = "Application";
          icon = "mustang";
          startupWMClass = "Mustang";
          comment = "Mustang - Video conference, chat, mail, calendar, files, contacts";
          categories = [ "Network" ];
          mimeTypes = [
            "message/rfc822"
            "x-scheme-handler/mailto"
          ];
          terminal = false;
        })
      ];
    };
  };
}
