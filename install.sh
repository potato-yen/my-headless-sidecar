#!/bin/bash
set -euo pipefail
[[ "$(uname -s)" == Darwin ]] || { echo 'macOS is required' >&2; exit 1; }
[[ $# == 0 || ( $# == 1 && "$1" == --no-start ) ]] || { echo 'Usage: ./install.sh [--no-start]' >&2; exit 1; }
root="$(cd "$(dirname "$0")" && pwd)"
app="$HOME/Library/Application Support/HeadlessSidecar"
plist="$HOME/Library/LaunchAgents/local.headless-sidecar.plist"
service="gui/$(id -u)/local.headless-sidecar"
"$root/scripts/build.sh"
# Stop an existing instance before replacing its executable.
if launchctl print "$service" >/dev/null 2>&1; then launchctl bootout "$service"; fi
umask 077
mkdir -p "$app" "$(dirname "$plist")"
cp "$root/.build/headless-sidecar" "$app/headless-sidecar"
cp "$root/scripts/run.sh" "$app/run.sh"
cp "$root/vendor/SidecarLauncher/LICENSE" "$app/SidecarLauncher-LICENSE"
cp "$root/vendor/SidecarLauncher/NOTICE.md" "$app/SidecarLauncher-NOTICE.md"
if [[ ! -e "$app/config.sh" ]]; then cp "$root/config.example.sh" "$app/config.sh"; fi
swift -module-cache-path "$root/.build/module-cache" "$root/scripts/plist.swift" "$app/run.sh" "$plist"
plutil -lint "$plist"
if [[ ${1:-} != --no-start ]]; then
    if ! "$app/run.sh" validate >/dev/null 2>&1; then
        if [[ -t 0 ]]; then
            "$app/run.sh" setup "$app/config.sh"
        else
            echo 'Run ./sidecar.sh setup in a terminal to select your iPad.' >&2
            exit 1
        fi
    fi
    "$app/run.sh" validate
    launchctl bootstrap "gui/$(id -u)" "$plist"
    echo "背景服務已啟動；接有實體外接螢幕時會暫停自動連線。"
fi
echo "Installed. Configuration: $app/config.sh"
