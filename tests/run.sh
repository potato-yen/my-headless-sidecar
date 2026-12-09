#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -module-cache-path .build/module-cache Sources/Policy.swift tests/main.swift -o .build/policy-tests
.build/policy-tests
swiftc -module-cache-path .build/module-cache Sources/Policy.swift Sources/Setup.swift tests/setup-main.swift -o .build/setup-tests
.build/setup-tests
swiftc -module-cache-path .build/module-cache Sources/Policy.swift Sources/Automation.swift tests/automation/main.swift -o .build/automation-tests
.build/automation-tests
swiftc -module-cache-path .build/module-cache Sources/Policy.swift Sources/Automation.swift Sources/Runtime.swift Sources/Session.swift tests/runtime/main.swift -o .build/runtime-tests
.build/runtime-tests
swiftc -module-cache-path .build/module-cache Sources/Policy.swift Sources/Automation.swift Sources/Runtime.swift Sources/Service.swift Sources/Setup.swift tests/daemon/Fakes.swift Sources/main.swift -o .build/test-daemon
./tests/daemon.sh
swiftc -module-cache-path .build/module-cache Sources/Policy.swift Sources/Automation.swift Sources/Runtime.swift Sources/Sidecar.swift tests/adapter/main.swift -o .build/adapter-tests
.build/adapter-tests
