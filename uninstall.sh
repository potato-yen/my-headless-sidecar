#!/bin/bash
set -euo pipefail
[[ $# == 0 || ( $# == 1 && "$1" == --purge ) ]] || { echo 'Usage: ./uninstall.sh [--purge]' >&2; exit 1; }
"$(dirname "$0")/sidecar.sh" stop
app="$HOME/Library/Application Support/HeadlessSidecar"
# Remove only this tool's known files. Preserve settings unless explicitly purged.
rm -f "$HOME/Library/LaunchAgents/local.headless-sidecar.plist" "$app/headless-sidecar" "$app/run.sh" "$app/SidecarLauncher-LICENSE" "$app/SidecarLauncher-NOTICE.md"
if [[ ${1:-} == --purge ]]; then rm -f "$app/config.sh"; fi
rmdir "$app" 2>/dev/null || true
echo 'Uninstalled (settings retained unless --purge was supplied).'
