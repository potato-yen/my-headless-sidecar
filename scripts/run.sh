#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
config="$HOME/Library/Application Support/HeadlessSidecar/config.sh"
set -a
if [[ ${1:-} == setup ]] && ! /bin/bash -n "$config"; then
    echo '設定檔語法有誤，將以預設值進行互動設定；確認儲存後才會覆寫。' >&2
elif [[ -f "$config" ]]; then
    source "$config"
fi
set +a
if [[ $# == 0 ]]; then set -- daemon; fi
umask 077
exec "$root/headless-sidecar" "$@"
