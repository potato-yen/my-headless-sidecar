#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
set -a
if [[ ${1:-} == setup ]] && ! /bin/bash -n "$root/config.sh"; then
    echo '設定檔語法有誤，將以預設值進行互動設定；確認儲存後才會覆寫。' >&2
else
    source "$root/config.sh"
fi
set +a
if [[ $# == 0 ]]; then set -- daemon; fi
exec "$root/headless-sidecar" "$@"
