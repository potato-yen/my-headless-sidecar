#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
task_tmp=$(mktemp -d)
trap 'rm -rf "$task_tmp"' EXIT
export HOME="$task_tmp/home with spaces"
mkdir -p "$HOME" "$task_tmp/bin"
export SIDECAR_TEST_SERVICE_PID=$$
cat > "$task_tmp/bin/launchctl" <<'MOCK'
#!/bin/bash
case $1 in
 print) [[ -e "$HOME/loaded" ]] && printf 'pid = %s\n' "$SIDECAR_TEST_SERVICE_PID" ;;
 bootstrap) touch "$HOME/loaded" ;;
 bootout) rm "$HOME/loaded" ;;
 *) exit 99 ;;
esac
MOCK
chmod +x "$task_tmp/bin/launchctl"
export PATH="$task_tmp/bin:$PATH"
cli=${1:-"$PWD/.build/package/bin/sidecar"}
"$cli" --help | grep -q 'setup'
[[ $("$cli" --version) == "sidecar $(./scripts/version.sh)" ]]
if "$cli" unknown; then exit 1; fi
if "$cli" start; then exit 1; fi
app="$HOME/Library/Application Support/HeadlessSidecar"
mkdir -p "$app"
printf "IPAD_NAME='test'\nCONNECTION_MODE=wireless\n" > "$app/config.sh"
"$cli" start
[[ -f "$HOME/loaded" ]]
plist="$HOME/Library/LaunchAgents/local.headless-sidecar.plist"
plutil -lint "$plist"
[[ $(plutil -extract ProgramArguments.1 raw "$plist") == "$PWD/.build/package/libexec/sidecar/run.sh" ]]
"$cli" restart
# Exercise status routing without querying a real iPad or real launchctl.
mkdir -p "$task_tmp/status-runtime"
sed "s|runtime='@SIDECAR_RUNTIME@'|runtime='$task_tmp/status-runtime'|" "$cli" > "$task_tmp/status-cli"
chmod +x "$task_tmp/status-cli"
export SIDECAR_TEST_NATIVE="$PWD/.build/package/libexec/sidecar/headless-sidecar"
cat > "$task_tmp/status-runtime/run.sh" <<'RUNNER'
#!/bin/bash
case $1 in
 automation-status) exec "$SIDECAR_TEST_NATIVE" "$@" ;;
 displays) echo '{"physicalExternalDisplay":false}' ;;
 snapshot) echo '{"reachable":[],"connected":[]}' ;;
 *) exit 99 ;;
esac
RUNNER
chmod +x "$task_tmp/status-runtime/run.sh"
swiftc -module-cache-path .build/module-cache Sources/Policy.swift Sources/Automation.swift Sources/Runtime.swift tests/status-fixture/main.swift -o .build/cli-status-fixture
.build/cli-status-fixture "$app/state.json" "$SIDECAR_TEST_SERVICE_PID"
"$task_tmp/status-cli" status > "$task_tmp/status.out"
grep -q 'SidecarErrorDomain (-501)' "$task_tmp/status.out"
grep -q 'Attempts: 3/3' "$task_tmp/status.out"
sed "s/\"processID\":$SIDECAR_TEST_SERVICE_PID/\"processID\":0/" "$app/state.json" > "$app/state.new"
mv "$app/state.new" "$app/state.json"
"$task_tmp/status-cli" status > "$task_tmp/status.out"
grep -q 'Automation: unavailable' "$task_tmp/status.out"
"$cli" uninstall
[[ ! -e "$HOME/loaded" && ! -e "$plist" && -e "$app/config.sh" && ! -e "$app/state.json" ]] || exit 1
"$cli" uninstall --purge
[[ ! -e "$app/config.sh" && -x "$cli" ]] || exit 1
echo 'Packaged CLI tests passed'
