import Foundation

func check(_ value: @autoclosure () -> Bool, _ message: String) {
    guard value() else { fatalError(message) }
}
final class Device: NSObject {
    @objc var name: String { "iPad" }
}
@objc(SidecarDisplayConfig) final class Config: NSObject {
    @objc var transport: Int64 = 0
}
final class Manager: NSObject {
    var onDiscovery: () -> Void = {}
    var requests = 0
    @objc func connectedDevices() -> [NSObject] { [] }
    @objc func devices() -> [NSObject] { onDiscovery(); return [Device()] }
    @objc(connectToDevice:completion:)
    func connect(_ device: NSObject, completion: @escaping @convention(block) (NSError?) -> Void) {
        requests += 1; completion(nil)
    }
    @objc(connectToDevice:withConfig:completion:)
    func connect(_ device: NSObject, config: NSObject, completion: @escaping @convention(block) (NSError?) -> Void) {
        requests += 1; completion(nil)
    }
}
for mode in ["auto", "wireless", "wired"] {
    let manager = Manager()
    let adapter = Sidecar(manager: manager)
    let settings = try Settings(values: ["IPAD_NAME": "iPad", "CONNECTION_MODE": mode])
    var eligible = true
    manager.onDiscovery = { eligible = false }
    do {
        try adapter.connect(settings, beforeRequest: {
            try guardedConnect(context: {
                ConnectionContext(physicalExternalDisplay: false, sidecarDisplayCount: 0,
                                  eligibility: eligible ? .ready : .locked)
            }, connect: {})
        })
        fatalError("state change during discovery accepted")
    } catch let failure as ConnectionFailure {
        check(failure.domain == "HeadlessSidecar.Deferred" && failure.message == "locked", "late guard must report skipped request")
    }
    check(manager.requests == 0, "all transports must guard after device discovery")
    manager.onDiscovery = {}
    eligible = true
    try adapter.connect(settings, beforeRequest: {})
    check(manager.requests == 1, "eligible request must invoke selected transport once")
}
print("All Sidecar adapter preflight tests passed")
