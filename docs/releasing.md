# Releasing sidecar

The public package is potato-yen/tap/sidecar, maintained in potato-yen/homebrew-tap.
The package compiles source locally; no bottles are currently published.

1. Update version in bin/sidecar and tests/cli.sh. Run tests/run.sh, scripts/build.sh, tests/cli.sh, tests/install.sh and shell syntax checks.
2. Commit all release source, push main, and create an immutable vX.Y.Z tag and GitHub release.
3. Download https://github.com/potato-yen/my-headless-sidecar/archive/refs/tags/vX.Y.Z.tar.gz and compute SHA-256.
4. Render packaging/sidecar.rb.in with @VERSION@ and @SHA256@ replaced. Keep @SIDECAR_RUNTIME@ intact: the formula replaces it at install time with Homebrew's opt_libexec path.
5. Test the formula from the tap, including brew test, sidecar --help, setup cancellation, and user service start/restart. Confirm the LaunchAgent uses the stable opt path and retains user settings. Commit/push the tap update after checks pass.
6. On upgrades, run sidecar restart. Stop/remove the user agent with sidecar uninstall before brew uninstall sidecar. Package files stay managed by Homebrew; user config and the agent live outside the package.

Source checkout development remains available via scripts/build.sh and .build/package/bin/sidecar. The original install.sh/sidecar.sh/uninstall.sh remain for compatibility with existing installations; public documentation uses the packaged CLI.

Hardware notes: the owner confirmed login auto-connect and monitor removal recovery with the MacBook lid open before this packaging change. Packaging does not change Sidecar or display detection behavior. Full first-time setup via a fresh macOS account and Intel hardware have not been verified.
