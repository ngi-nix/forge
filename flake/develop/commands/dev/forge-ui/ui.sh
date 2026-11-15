#!/usr/bin/env bash
# shellcheck disable=SC2050
set -eu

rootDir="$(git rev-parse --show-toplevel)"
cd "$rootDir"

listenPort="${listenPort:-@defaultListenPort@}"

unit=ngi_nix_dev-"$listenPort"
slice=session-"$unit"

nix="$(command -v nix)"
elm_review="$(command -v elm-review)"
elm_watch="$(command -v elm-watch)"

# Progress message, in bold on a terminal.
function msg {
	if [ -t 1 ]; then
		printf '\033[1m==> %s\033[0m\n' "$*"
	else
		printf '==> %s\n' "$*"
	fi
}

# Run a `watchman` command, and print its JSON response only if it fails.
function watchman_quiet {
	local response
	if ! response="$(watchman "$@")"; then
		printf '%s\n' "$response" >&2
		return 1
	fi
}

function clean {
	# Not loaded when no dev server is running.
	systemctl --user stop "$slice".slice 2>/dev/null || true
	rm -f /run/user/"$UID"/systemd/user/"$unit"-*
	rm -rf "$rootDir"/ui/build
}

function onExit {
	clean
	watchman trigger-del . "$unit"-backend >/dev/null 2>&1 || true
	watchman watch-del . >/dev/null 2>&1 || true
}

trap onExit EXIT
msg "Stopping previous dev server on port $listenPort (if any)"
clean

# Warning(correctness): when using `nix build`,
# be careful to either register the resulting output(s)
# in $rootDir/ui/build as roots to nix's garbage-collector (GC)
# by using `-o`, or to copy files out of the Nix store.
# Otherwise the GC can remove the results at any moment.

msg "Configuring dev server services"
if [ "@mockBackend@" = "true" ]; then
	# Using the explicit path from our devshell environment
	BACKEND_COMMAND="$DEVSHELL_DIR/bin/dev-ui-config @numApps@ @numPackages@ \"$rootDir/ui/build/forge-config.json\""
	# Mock applications have no screenshots.
	# An empty `ExecStart=` would remove the commands before it.
	SCREENSHOTS_COMMAND="$(type -P true)"
else
	BACKEND_COMMAND="$nix build -f \"$rootDir\" _forge.config -o \"$rootDir/ui/build/forge-config.json\" --show-trace"
	SCREENSHOTS_COMMAND="$nix build -f \"$rootDir\" _forge.screenshots -o \"$rootDir/ui/build/app-screenshots\" --show-trace"
fi

systemctl --user edit --runtime --force --full "$unit"-backend.service --stdin <<EOT
[Unit]

[Service]
Type=oneshot
RemainAfterExit=yes
Slice=$slice.slice
Environment=PATH=$PATH
WorkingDirectory=$rootDir
ExecStart=$nix run -f "$rootDir" _forge.ui-dev --show-trace
ExecStart=$BACKEND_COMMAND
ExecStart=$SCREENSHOTS_COMMAND
ExecStart=$rootDir/flake/develop/commands/dev/forge-ui/build_app_resources.py
EOT

systemctl --user edit --runtime --force --full "$unit"-elm-watch.service --stdin <<EOT
[Unit]
After=$unit-backend.service
Wants=$unit-backend.service

[Service]
Type=simple
Slice=$slice.slice
WorkingDirectory=$rootDir/ui
Environment=ELM_WATCH_HOST="${ELM_WATCH_HOST:-"127.0.0.1"}"
Environment=PATH=$(dirname "$elm_review"):$PATH
ExecStart=$elm_watch hot
EOT

# Remark(correctness): --serve-fallback= prevents 404 errors
# eg. on forge-config.json
# but required to reload in the browser at non-root URLs.
# Remark(correctness): --serve ignores NODE_PATH,
# thus --alias: points to the packages in build/node_modules.
systemctl --user edit --runtime --force --full "$unit"-esbuild.service --stdin <<EOT
[Unit]
After=$unit-elm-watch.service
Requires=$unit-elm-watch.service

[Service]
Type=simple
Slice=$slice.slice
WorkingDirectory=$rootDir/ui
Environment=PATH=$PATH
ExecStart=@runtimeShell@ -xc 'shopt -s nullglob; exec esbuild \\
  --bundle \\
  --external:"*.ttf" \\
  --external:"*.woff2" \\
  --external:"*.woff" \\
  --alias:@bjorn3/browser_wasi_shim=./build/node_modules/@bjorn3/browser_wasi_shim \\
  --loader:.html=copy \\
  --loader:.svg=copy \\
  --loader:.png=copy \\
  --outbase=src \\
  --outdir=build \\
  --serve=$listenPort \\
  --servedir=build \\
  --serve-fallback=src/index.html \\
  --sourcemap=external \\
  --watch=forever \\
  src/**/*.css \\
  src/**/*.html \\
  src/**/*.js \\
  src/**/*.svg \\
  src/**/*.png'
EOT

# Note: using `watchman watch-project`
# would not support working in a non-default git-worktree or jj-workspace.
# Remark(resiliency): if the systemd unit in watchman fails,
# `systemctl --user reset-failed`
# needs to be called (eg. by rerunning this script).
msg "Watching forge/, recipes/ and docs/ for changes"
watchman_quiet watch .
watchman_quiet -j <<EOT
[ "trigger"
, "$PWD"
, {
    "name": "$unit-backend",
    "command": [ "systemctl", "--user", "restart", "$unit-backend.service"
               ],
    "append_files": false,
    "expression": [
      "anyof",
      [
        "pcre",
        "^(forge|recipes)/.*\\\.nix\$",
        "wholename",
        {"includedotfiles": false}
      ],
      [
        "pcre",
        "^docs/.*",
        "wholename",
        {"includedotfiles": false}
      ]
    ]
  }
]
EOT

msg "Starting dev server"
systemctl --user restart --no-block \
	"$unit"-esbuild.service

cat <<EOT

  Forge development server is starting at http://localhost:$listenPort .
  It might take some time to build all dependencies during the first start.

  Press Ctrl+C to stop.

EOT
journalctl --since "-5s" --user -f \
	-u "$unit"-backend.service \
	-u "$unit"-elm-watch.service \
	-u "$unit"-esbuild.service
