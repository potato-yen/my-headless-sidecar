// Derived from SidecarLauncher, Copyright (c) 2023 Jovany Ocasio.
// MIT license: vendor/SidecarLauncher/LICENSE
import Foundation

final class Sidecar {
    let manager: NSObject
    init(manager: NSObject) { self.manager = manager }
    init() throws {
        guard dlopen("/System/Library/PrivateFrameworks/SidecarCore.framework/SidecarCore", RTLD_LAZY) != nil,
              let type = NSClassFromString("SidecarDisplayManager") as? NSObject.Type,
              type.responds(to: NSSelectorFromString("sharedManager")),
              let object = type.perform(NSSelectorFromString("sharedManager"))?.takeUnretainedValue() as? NSObject else {
            throw Failure.message("SidecarCore manager unavailable")
        }
        manager = object
    }
    func devices(_ selector: String) throws -> [NSObject] {
        let sel = NSSelectorFromString(selector)
        guard manager.responds(to: sel),
              let list = manager.perform(sel)?.takeUnretainedValue() as? [NSObject] else {
            throw Failure.message("Unsupported SidecarCore query: \(selector)")
        }
        return list
    }
    func name(_ device: NSObject) throws -> String {
        let sel = NSSelectorFromString("name")
        guard device.responds(to: sel), let value = device.perform(sel)?.takeUnretainedValue() as? String else {
            throw Failure.message("Sidecar device has no name")
        }
        return value
    }
    func snapshot() throws -> Snapshot {
        try Snapshot(reachable: devices("devices").map(name), connected: devices("connectedDevices").map(name))
    }
    func connect(_ settings: Settings, beforeRequest: () throws -> Void) throws {
        // Recheck inside the worker to avoid racing a user-initiated connection.
        if try devices("connectedDevices").contains(where: { try name($0) == settings.name }) { return }
        let matches = try devices("devices").filter { try name($0) == settings.name }
        guard matches.count == 1 else { throw Failure.message("Target unavailable or name ambiguous") }
        let lock = NSLock()
        var completed = false
        var failure: NSError?
        let callback: @convention(block) (NSError?) -> Void = { error in
            lock.lock(); failure = error; completed = true; lock.unlock()
        }
        if settings.mode == .auto {
            let selector = NSSelectorFromString("connectToDevice:completion:")
            guard manager.responds(to: selector) else { throw Failure.message("Connect API unavailable") }
            try beforeRequest()
            manager.perform(selector, with: matches[0], with: callback)
        } else {
            guard let type = NSClassFromString("SidecarDisplayConfig") as? NSObject.Type else {
                throw Failure.message("SidecarDisplayConfig unavailable")
            }
            let config = type.init()
            let setter = NSSelectorFromString("setTransport:")
            let selector = NSSelectorFromString("connectToDevice:withConfig:completion:")
            guard config.responds(to: setter), manager.responds(to: selector) else {
                throw Failure.message("Transport selection API unavailable")
            }
            let set = unsafeBitCast(config.method(for: setter), to: (@convention(c) (AnyObject, Selector, Int64) -> Void).self)
            set(config, setter, settings.mode == .wired ? 2 : 1)
            let connect = unsafeBitCast(manager.method(for: selector), to: (@convention(c) (AnyObject, Selector, AnyObject, AnyObject, AnyObject) -> Void).self)
            try beforeRequest()
            connect(manager, selector, matches[0], config, callback as AnyObject)
        }
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline {
            lock.lock(); let done = completed; let error = failure; lock.unlock()
            if done { if let error = error { throw error }; return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        throw Failure.message("Sidecar completion timed out")
    }
}
