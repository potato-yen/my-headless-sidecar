#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
pattern='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
tag=
commit=
# Archives may be unpacked inside another Git repository; never inherit its tags.
if [[ -e .git ]]; then
    tag=$(git describe --tags --exact-match --match 'v[0-9]*' HEAD 2>/dev/null || true)
    commit=$(git rev-parse --short HEAD 2>/dev/null || true)
fi
if [[ -n ${SIDECAR_VERSION:-} ]]; then
    [[ $SIDECAR_VERSION =~ $pattern ]] || { echo 'Invalid SIDECAR_VERSION; expected X.Y.Z.' >&2; exit 1; }
    if [[ -n $tag ]] && [[ $(git rev-parse --verify "refs/tags/v$SIDECAR_VERSION^{commit}" 2>/dev/null || true) != "$(git rev-parse HEAD)" ]]; then
        echo 'SIDECAR_VERSION does not match the checkout tag.' >&2
        exit 1
    fi
    echo "$SIDECAR_VERSION"
elif [[ $tag == v* && ${tag#v} =~ $pattern ]] && git diff --quiet HEAD --; then
    echo "${tag#v}"
else
    echo "0.0.0-dev${commit:++$commit}"
fi
