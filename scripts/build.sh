#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -O -module-cache-path .build/module-cache Sources/Policy.swift Sources/Setup.swift Sources/Displays.swift Sources/Sidecar.swift Sources/main.swift -o .build/headless-sidecar
