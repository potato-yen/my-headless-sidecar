import Foundation
import AppKit
import CoreGraphics
import IOKit

func isSidecarDisplay(vendor: UInt32, product: UInt32) -> Bool {
    // Sidecar's Apple/iPad display identity, observed in WindowServer records.
    vendor == 0x6161706c && product == 0x69506164
}

func sessionEligibility(session: [String: Any]?, expectedUID: UInt32, lidClosed: Bool?,
                        screenAwake: Bool, isDesktop: Bool) -> MacEligibility {
    guard let session = session,
          let onConsole = session["kCGSSessionOnConsoleKey"] as? Bool,
          let loggedIn = (session["kCGSessionLoginDoneKey"] ?? session["kCGSSessionLoginDoneKey"]) as? Bool,
          let userID = session["kCGSSessionUserIDKey"] as? NSNumber else { return .unavailable }
    // The locked key is omitted by WindowServer in an unlocked session.
    var locked = false
    if let raw = session["CGSSessionScreenIsLocked"] {
        guard CFGetTypeID(raw as CFTypeRef) == CFBooleanGetTypeID(), let value = raw as? Bool else { return .unavailable }
        locked = value
    }
    guard onConsole && loggedIn && userID.uint32Value == expectedUID && !locked else { return .locked }
    if lidClosed == true { return .lidClosed }
    if lidClosed == nil && !isDesktop { return .unavailable }
    return screenAwake ? .ready : .screenAsleep
}

func isKnownDesktopModel(_ model: String?) -> Bool {
    guard let model = model else { return false }
    return ["Macmini", "MacStudio", "MacPro", "iMac"].contains { model.hasPrefix($0) }
}

private func desktopHardware() -> Bool {
    let platform = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
    guard platform != 0 else { return false }
    defer { IOObjectRelease(platform) }
    let data = IORegistryEntryCreateCFProperty(platform, "model" as CFString, kCFAllocatorDefault, 0)?
        .takeRetainedValue() as? Data
    return isKnownDesktopModel(data.flatMap { String(data: $0, encoding: .utf8) })
}

func macEligibility(screenAwake: Bool) -> MacEligibility {
    let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
    guard root != 0 else { return .unavailable }
    defer { IOObjectRelease(root) }
    let lid = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?
        .takeRetainedValue() as? Bool
    return sessionEligibility(session: CGSessionCopyCurrentDictionary() as? [String: Any], expectedUID: getuid(),
                              lidClosed: lid, screenAwake: screenAwake, isDesktop: lid == nil && desktopHardware())
}

// Record brief interruptions even when the Mac sleeps and wakes between polls.
// Notifications only inhibit new requests; no power assertions/settings are changed.
final class SessionMonitor {
    private var sleeping = false
    private var interrupted = false
    private var observers: [NSObjectProtocol] = []
    private var lockObserver: NSObjectProtocol?
    private let center: NotificationCenter
    init(center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.center = center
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
    func observe(_ context: ConnectionContext, acknowledgeInterruption: Bool) -> ConnectionContext {
        let blocked = sleeping || interrupted
        if acknowledgeInterruption { interrupted = false }
        guard blocked else { return context }
        return ConnectionContext(physicalExternalDisplay: context.physicalExternalDisplay,
                                 sidecarDisplayCount: context.sidecarDisplayCount, eligibility: .sleeping)
    }
    deinit {
        for observer in observers { center.removeObserver(observer) }
        if let observer = lockObserver { DistributedNotificationCenter.default().removeObserver(observer) }
    }
}
