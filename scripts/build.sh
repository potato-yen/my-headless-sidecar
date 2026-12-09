#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(./scripts/version.sh)
mkdir -p .build
swiftc -O -module-cache-path .build/module-cache Sources/Policy.swift Sources/Automation.swift Sources/Runtime.swift Sources/Session.swift Sources/Service.swift Sources/Setup.swift Sources/Displays.swift Sources/Sidecar.swift Sources/main.swift -o .build/headless-sidecar

package=.build/package
mkdir -p "$package/bin" "$package/libexec/sidecar"
sed "s/@SIDECAR_VERSION@/$version/g" bin/sidecar > "$package/bin/sidecar"
chmod +x "$package/bin/sidecar"
cp .build/headless-sidecar scripts/run.sh config.example.sh "$package/libexec/sidecar/"
cp vendor/SidecarLauncher/LICENSE "$package/libexec/sidecar/SidecarLauncher-LICENSE"
cp vendor/SidecarLauncher/NOTICE.md "$package/libexec/sidecar/SidecarLauncher-NOTICE.md"
