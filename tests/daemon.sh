#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
executable=${1:-"$PWD/.build/test-daemon"}
task_tmp=$(mktemp -d)
daemon_pid=''
cleanup() {
    if [[ -n $daemon_pid ]]; then kill "$daemon_pid" 2>/dev/null || true; wait "$daemon_pid" 2>/dev/null || true; fi
    rm -rf "$task_tmp"
}
trap cleanup EXIT
mkdir -p "$task_tmp/home"
state="$task_tmp/home/Library/Application Support/HeadlessSidecar/state.json"
context() {
    printf '{"physicalExternalDisplay":false,"sidecarDisplayCount":%s,"eligibility":"%s"}\n' "$1" "$2" > "$task_tmp/context.new"
    mv "$task_tmp/context.new" "$task_tmp/context.json"
}
snapshot() {
    printf '{"reachable":["iPad"],"connected":%s}\n' "$1" > "$task_tmp/snapshot.new"
    mv "$task_tmp/snapshot.new" "$task_tmp/snapshot.json"
}
await_state() {
    for ((i=0; i<200; i++)); do
        if [[ -f $state ]] && grep -q "$1" "$state"; then return; fi
        sleep 0.1
    done
    echo "Timed out waiting for $1" >&2
    cat "$task_tmp/daemon.log" >&2
    exit 1
}
context 0 locked
snapshot '[]'
printf '{"domain":"SidecarErrorDomain","code":-201,"message":"timeout"}\n' > "$task_tmp/failure.json"
: > "$task_tmp/requests"
env HOME="$task_tmp/home" IPAD_NAME=iPad POLL_INTERVAL=1 BACKOFF_MAX=1 SIDECAR_TEST_FIXTURE="$task_tmp" "$executable" daemon > "$task_tmp/daemon.log" 2>&1 &
daemon_pid=$!
await_state '"reason":"locked"'
[[ ! -s "$task_tmp/requests" ]]
context 0 ready
await_state '"state":"paused-failures"'
[[ $(wc -l < "$task_tmp/requests") -eq 3 ]]
sleep 2
[[ $(wc -l < "$task_tmp/requests") -eq 3 ]]
context 1 ready
await_state '"state":"session-inconsistent"'
[[ $(wc -l < "$task_tmp/requests") -eq 3 ]]
context 0 ready
await_state '"state":"paused-failures"'
context 0 locked
await_state '"reason":"locked"'
printf '{"domain":"SidecarErrorDomain","code":-501,"message":"SIDECAR_TEST_PRIVATE_DETAIL"}\n' > "$task_tmp/failure.json"
context 0 ready
await_state '"state":"settling"'
await_state '"state":"paused-failures"'
[[ $(wc -l < "$task_tmp/requests") -eq 4 ]]
sleep 2
[[ $(wc -l < "$task_tmp/requests") -eq 4 ]]
env HOME="$task_tmp/home" "$executable" automation-status "$daemon_pid" > "$task_tmp/status.txt"
grep -q 'paused-failures' "$task_tmp/status.txt"
grep -q 'SidecarErrorDomain (-501)' "$task_tmp/status.txt"
env HOME="$task_tmp/home" "$executable" automation-status 0 | grep -q 'unavailable'
context 1 ready
snapshot '["iPad"]'
await_state '"state":"connected"'
sleep 1
snapshot '[]'
context 0 ready
await_state '"state":"paused-failures"'
[[ $(wc -l < "$task_tmp/requests") -eq 4 ]]
# Query persisted unified logs, not stderr: NSLog output can be private/redacted.
/usr/bin/log show --last 5m --style compact --predicate "processID == $daemon_pid AND eventMessage BEGINSWITH \"HeadlessSidecar:\"" > "$task_tmp/unified.log"
grep -q 'HeadlessSidecar: paused: locked' "$task_tmp/unified.log"
grep -q 'SidecarErrorDomain (-501)' "$task_tmp/unified.log"
if grep -q 'SIDECAR_TEST_PRIVATE_DETAIL' "$task_tmp/unified.log"; then
    echo 'Private diagnostic detail was exposed in persisted logs' >&2
    exit 1
fi
echo 'All isolated daemon tests passed (including readable persisted logs)'
