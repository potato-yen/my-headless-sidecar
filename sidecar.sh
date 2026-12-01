#!/bin/bash
set -euo pipefail
app="$HOME/Library/Application Support/HeadlessSidecar"
plist="$HOME/Library/LaunchAgents/local.headless-sidecar.plist"
service="gui/$(id -u)/local.headless-sidecar"
case ${1:-status} in
    start)
        "$app/run.sh" validate
        if ! launchctl print "$service" >/dev/null 2>&1; then launchctl bootstrap "gui/$(id -u)" "$plist"; fi
        ;;
    stop)
        if launchctl print "$service" >/dev/null 2>&1; then launchctl bootout "$service"; fi
        ;;
    restart) "$0" stop; "$0" start ;;
    status)
        launchctl print "$service" || { echo 'Background service is not loaded' >&2; exit 1; }
        "$app/run.sh" snapshot
        ;;
    displays) "$app/run.sh" displays ;;
    devices) "$app/run.sh" snapshot ;;
    logs) /usr/bin/log show --last 1h --style compact --predicate 'eventMessage BEGINSWITH "HeadlessSidecar:"' ;;
    *) echo 'Usage: ./sidecar.sh start|stop|restart|status|devices|displays|logs' >&2; exit 1 ;;
esac
