Sources/Sidecar.swift adapts the runtime loading, device discovery and connection
invocation from Ocasio-J/SidecarLauncher, commit
4b7a9df950a64239b2a073428f0390fc16934a9e (MIT, Jovany Ocasio).
https://github.com/Ocasio-J/SidecarLauncher/blob/4b7a9df950a64239b2a073428f0390fc16934a9e/SidecarLauncher/main.swift

Changes: checked selectors and types, connected-device query, strict matching,
transport selection and bounded completion wait. Wireless transport 1 and the
connectedDevices selector are private API assumptions, not verified guarantees.

Also reviewed Ghost96-26/headless-sidecar at
9e5feded4a49426475df0cc081956043c5b57d4a (src/common.sh, src/daemon.sh).
Its USB gating and BetterDisplay status detection were not reused.
