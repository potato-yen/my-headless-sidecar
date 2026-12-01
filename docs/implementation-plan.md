# Headless Sidecar MVP

Source of requirements: `../requirments.md`.

Use the SidecarLauncher private SidecarCore API in a Swift command-line process, with a testable pure retry/configuration layer. Shell scripts compile and manage a per-user LaunchAgent. No dependencies or UI automation.

1. Add validated settings and retry policy with executable Swift tests; commit independently.
2. Add attributed SidecarCore adapter and bounded daemon/diagnostic commands. Query connected devices separately from reachable devices; unknown API state must fail visibly rather than reconnect blindly.
3. Add idempotent install/start/stop/status/uninstall scripts, documentation and manual acceptance steps; verify and commit.

Modes: wired forces upstream transport 2; wireless uses transport 1 (experimental private value); auto delegates transport choice to SidecarCore. Never infer target USB identity from the presence of any iPad.

Verification: pure tests cover invalid configuration, defaults, duplicate target names, retries, saturation and reset; compile native adapter and validate shell/plist output. Hardware tests require a compatible, signed-in Mac/iPad and remain explicitly unverified unless actually exercised.
