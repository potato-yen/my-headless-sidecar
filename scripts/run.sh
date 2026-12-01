#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
set -a
source "$root/config.sh"
set +a
exec "$root/headless-sidecar" "${1:-daemon}"
