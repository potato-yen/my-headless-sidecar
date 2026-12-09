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

## Automatic reconnects and recovery

New connection requests pause while a physical monitor is attached, the MacBook lid is closed, the Mac is locked or sleeping, or its displays are asleep. Unknown Mac session state also pauses requests. This uses macOS's logical display state, so a damaged but logically awake built-in panel can still allow connection. Existing Sidecar sessions are preserved; power and display arrangement settings are not changed.

After startup or returning to an eligible state, the service waits five seconds before connecting. It allows at most three unsuccessful or unconfirmed attempts per round, with increasing backoff up to `BACKOFF_MAX`. A Sidecar `-501` virtual display error pauses further attempts immediately. Requests skipped because conditions changed do not consume this budget. A callback alone does not confirm attachment: the service also checks the API session and an online Sidecar display, and waits for 30 seconds of consistent observations before clearing the attempt budget. These observations cannot verify live video on the iPad.

Open the MacBook and wake/unlock the Mac to allow a new round, or run `sidecar restart` explicitly. Removing a physical monitor also allows a new round when the Mac is eligible. iPad reachability changes alone do not reset the limit. Repeated failure is left paused rather than retried indefinitely, even if the Mac is configured never to sleep on power.

Use `sidecar status` to see the pause reason, attempt count and last error. `sidecar logs` shows state transitions from the past hour; it is a history query, and idle polling does not add entries. State and error codes are readable; free-form system error details remain private in unified logs and are available through `status` when retained. `session-retained` means the API reports a connection without an online Sidecar display; `session-inconsistent` means an online Sidecar display exists without the target API session. New requests wait in both cases to avoid disturbing an existing session or creating a duplicate display. Display detection conservatively considers any online display with Sidecar's Apple/iPad identity; an offline display retained only inside WindowServer may not appear in this query, so the `-501` pause remains a separate safeguard.

If a session stays inconsistent, keep automatic requests stopped with `sidecar stop`, then inspect/disconnect the stale Sidecar session using macOS's native controls when a working display is available. Once it is cleared, run `sidecar start`. `restart` restarts this tool's background service; it does not reset Apple's Sidecar components or force an existing connection to reconnect. If native Sidecar also remains stuck, save your work before restarting the affected Mac/iPad.

`sidecar displays` reports display IDs, vendor/product/serial values, the main display, sleep state and mirroring relationships for diagnosis. This tool does not choose the main display. Runtime automation status is stored locally in `~/Library/Application Support/HeadlessSidecar/state.json`; status from a different service process (checked by PID and process start time) or an expired observation is reported as unavailable.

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
