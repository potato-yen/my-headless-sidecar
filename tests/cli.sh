#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
task_tmp=$(mktemp -d)
trap 'rm -rf "$task_tmp"' EXIT
export HOME="$task_tmp/home with spaces"
mkdir -p "$HOME" "$task_tmp/bin"
cat > "$task_tmp/bin/launchctl" <<'MOCK'
#!/bin/bash
case $1 in
 print) [[ -e "$HOME/loaded" ]] ;;
 bootstrap) touch "$HOME/loaded" ;;
 bootout) rm "$HOME/loaded" ;;
 *) exit 99 ;;
esac
MOCK
chmod +x "$task_tmp/bin/launchctl"
export PATH="$task_tmp/bin:$PATH"
cli="$PWD/.build/package/bin/sidecar"
"$cli" --help | rg 'setup' >/dev/null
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
"$cli" uninstall
[[ ! -e "$HOME/loaded" && ! -e "$plist" && -e "$app/config.sh" ]]
"$cli" uninstall --purge
[[ ! -e "$app/config.sh" && -x "$cli" ]]
echo 'Packaged CLI tests passed'
