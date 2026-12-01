#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Use an isolated HOME and mocked launchctl: never alter the real GUI session.
task_tmp=$(mktemp -d)
trap 'rm -rf "$task_tmp"' EXIT
export HOME="$task_tmp/home & test"
mkdir -p "$HOME" "$task_tmp/bin"
cat > "$task_tmp/bin/launchctl" <<'MOCK'
#!/bin/bash
case $1 in
print) exit 1 ;;
*) echo 'Unexpected launchctl mutation in --no-start test' >&2; exit 99 ;;
esac
MOCK
chmod +x "$task_tmp/bin/launchctl"
export PATH="$task_tmp/bin:$PATH"
./install.sh --no-start
app="$HOME/Library/Application Support/HeadlessSidecar"
plist="$HOME/Library/LaunchAgents/local.headless-sidecar.plist"
[[ -x "$app/headless-sidecar" ]]
[[ $(plutil -extract ProgramArguments.1 raw "$plist") == "$app/run.sh" ]]
printf "IPAD_NAME='Preserved iPad'\n" > "$app/config.sh"
./install.sh --no-start
[[ $(cat "$app/config.sh") == "IPAD_NAME='Preserved iPad'" ]]
printf "IPAD_NAME='x'\nPOLL_INTERVAL=0\n" > "$app/config.sh"
if ./sidecar.sh start; then echo 'Invalid configuration accepted' >&2; exit 1; fi
./uninstall.sh
[[ -f "$app/config.sh" && ! -e "$plist" && ! -e "$app/headless-sidecar" ]]
./uninstall.sh --purge
[[ ! -e "$app/config.sh" ]]
echo 'Isolated install/uninstall tests passed'
