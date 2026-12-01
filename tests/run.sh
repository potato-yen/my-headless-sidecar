#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -module-cache-path .build/module-cache Sources/Policy.swift tests/main.swift -o .build/policy-tests
.build/policy-tests
swiftc -module-cache-path .build/module-cache Sources/Policy.swift Sources/Setup.swift tests/setup-main.swift -o .build/setup-tests
.build/setup-tests
