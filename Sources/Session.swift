import Foundation
import AppKit
import CoreGraphics
import IOKit

func isSidecarDisplay(vendor: UInt32, product: UInt32) -> Bool {
    // Sidecar's Apple/iPad display identity, observed in WindowServer records.
    vendor == 0x6161706c && product == 0x69506164
}

func sessionEligibility(session: [String: Any]?, expectedUID: UInt32, lidClosed: Bool?,
                        screenAwake: Bool, hasBuiltinDisplay: Bool) -> MacEligibility {
    guard let session = session,
          let onConsole = session["kCGSSessionOnConsoleKey"] as? Bool,
          let loggedIn = (session["kCGSessionLoginDoneKey"] ?? session["kCGSSessionLoginDoneKey"]) as? Bool,
          let userID = session["kCGSSessionUserIDKey"] as? NSNumber else { return .unavailable }
    // The locked key is omitted by WindowServer in an unlocked session.
    let locked = session["CGSSessionScreenIsLocked"] as? Bool ?? false
    guard onConsole && loggedIn && userID.uint32Value == expectedUID && !locked else { return .locked }
    if lidClosed == true { return .lidClosed }
    if lidClosed == nil && hasBuiltinDisplay { return .unavailable }
    return screenAwake ? .ready : .screenAsleep
}

func macEligibility(screenAwake: Bool, hasBuiltinDisplay: Bool) -> MacEligibility {
    let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
    guard root != 0 else { return .unavailable }
    defer { IOObjectRelease(root) }
    let lid = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?
        .takeRetainedValue() as? Bool
    return sessionEligibility(session: CGSessionCopyCurrentDictionary() as? [String: Any], expectedUID: getuid(),
                              lidClosed: lid, screenAwake: screenAwake, hasBuiltinDisplay: hasBuiltinDisplay)
}

// Record brief interruptions even when the Mac sleeps and wakes between polls.
// Notifications only inhibit new requests; no power assertions/settings are changed.
final class SessionMonitor {
    private var sleeping = false
    private var interrupted = false
    private var observers: [NSObjectProtocol] = []
    private var lockObserver: NSObjectProtocol?
    init() {
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.sleeping = true; self?.interrupted = true
        })
        observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.sleeping = false
        })
        observers.append(center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.interrupted = true
        })
        lockObserver = DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.interrupted = true
        }
    }
    func interruptedOrSleeping() -> Bool {
        let blocked = sleeping || interrupted
        interrupted = false
        return blocked
    }
    deinit {
        for observer in observers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        if let observer = lockObserver { DistributedNotificationCenter.default().removeObserver(observer) }
    }
}
