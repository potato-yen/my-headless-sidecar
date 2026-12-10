# My Headless Sidecar

English · [繁體中文](README_zh.md)

Automatically connect your iPad as an additional Mac display after login. Designed for MacBooks with an unusable built-in screen: use a physical monitor at home and an iPad when away.

When a physical external monitor is attached, automatic iPad connection pauses. Disconnect the monitor to resume. Existing Sidecar sessions are preserved.

## Why CLI-first?

A display recovery tool should not depend on a working display.

Sidecar is designed to remain operable even when your Mac has no usable screen. Its background service can be controlled directly from a terminal, through blind keyboard navigation, or remotely via SSH.

No GUI, no virtual display, no third-party display management software. Just automatic Sidecar connections with manual control when you need it.

## Requirements

- A Mac and iPad that support Apple's Sidecar and can connect using the native macOS controls.
- Xcode Command Line Tools for the initial source build.
- A logged-in, unlocked macOS desktop session with the display awake. This tool cannot unlock FileVault or log in for you.
- Keep the MacBook lid open when using the iPad without a physical monitor. Disconnecting the last monitor with the lid closed can put the Mac to sleep.
- For wireless use, enable the Wi-Fi, Bluetooth, Handoff and account settings required by Apple Sidecar. For wired use, first trust the Mac on the iPad.

## Install and enable

```sh
brew install potato-yen/tap/sidecar
sidecar setup
```

The setup wizard discovers reachable iPads, asks you to select a device and connection mode, and saves your choices. Press Enter to accept a single detected iPad, or enter its number when multiple devices are listed. Use `r` to retry discovery and `q` to cancel.

Confirming setup starts the background service and enables it at login. With a physical monitor attached, the service waits without requesting an iPad connection. Open and unlock your iPad, keep the MacBook open, then disconnect the monitor to try the portable setup.

Run `sidecar setup` again to change the target or mode. Existing settings are retained across package upgrades.

## Commands

```sh
sidecar --help        # List available commands
sidecar --version     # Show the installed version
sidecar setup         # Select an iPad and mode; enable/restart the service
sidecar start         # Start now and enable at login
sidecar stop          # Stop until the next login
sidecar restart       # Apply settings changes or a package upgrade
sidecar status        # Show service, automation, display and iPad status
sidecar devices       # List reachable and connected iPads
sidecar displays      # Show physical monitor detection and display topology
sidecar logs          # Show recent service logs
```

Settings are stored in `~/Library/Application Support/HeadlessSidecar/config.sh`. Advanced users can change `POLL_INTERVAL` (default: 5 seconds) and `BACKOFF_MAX` (default: 60 seconds), then run `sidecar restart`.

After repeated connection failures, automatic attempts pause to avoid repeated alerts. Check `sidecar status` or `sidecar logs`, then run `sidecar restart` when you are ready to try again.

## Update

```sh
brew update
brew upgrade sidecar
sidecar restart
```

## Uninstall

Remove the user service first, then the Homebrew package:

```sh
sidecar uninstall
brew uninstall sidecar
```

To also remove saved settings, use `sidecar uninstall --purge` before removing the package. Removing the service does not disconnect an existing Sidecar session.

Release maintainers: see [the release guide](docs/releasing.md) for tag-based automation and manual fallback.
