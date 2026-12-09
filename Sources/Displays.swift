import Foundation
import CoreGraphics
import IOKit

struct DisplayDetail: Codable {
    let id: UInt32
    let vendor: UInt32
    let product: UInt32
    let serial: UInt32
    let builtin: Bool
    let main: Bool
    let asleep: Bool
    let mirrors: UInt32
    var sidecar: Bool { isSidecarDisplay(vendor: vendor, product: product) }
}
struct DisplayStatus: Codable {
    let physicalExternalDisplay: Bool
    let displays: [DisplayDetail]
    var context: ConnectionContext {
        ConnectionContext(physicalExternalDisplay: physicalExternalDisplay,
                          sidecarDisplayCount: displays.filter { $0.sidecar }.count,
                          eligibility: macEligibility(screenAwake: displays.contains { !$0.asleep },
                                                      hasBuiltinDisplay: displays.contains { $0.builtin }))
    }
}

func displayStatus() throws -> DisplayStatus {
    var hardware = Set<DisplayIdentity>()
    // Apple Silicon stores EDID product attributes on IOMobileFramebuffer;
    // Intel typically exposes DisplayVendorID/DisplayProductID on IODisplayConnect.
    for className in ["IOMobileFramebuffer", "IODisplayConnect"] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS else {
            throw Failure.message("Cannot query display hardware registry")
        }
        defer { IOObjectRelease(iterator) }
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            defer { IOObjectRelease(service) }
            func property(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            if let attrs = property("DisplayAttributes") as? [String: Any],
               let product = attrs["ProductAttributes"] as? [String: Any],
               let vendor = product["LegacyManufacturerID"] as? NSNumber,
               let model = product["ProductID"] as? NSNumber {
                hardware.insert(DisplayIdentity(vendor: vendor.uint32Value, product: model.uint32Value))
            }
            if let info = IODisplayCreateInfoDictionary(service, 0)?.takeRetainedValue() as? [String: Any],
               let vendor = info["DisplayVendorID"] as? NSNumber,
               let model = info["DisplayProductID"] as? NSNumber {
                hardware.insert(DisplayIdentity(vendor: vendor.uint32Value, product: model.uint32Value))
            }
        }
    }
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(0, nil, &count) == .success else {
        throw Failure.message("Cannot query online displays")
    }
    // Headroom handles displays added between the count and list queries.
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(count) + 16)
    guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else {
        throw Failure.message("Cannot enumerate online displays")
    }
    let online = ids.prefix(Int(count)).map {
        OnlineDisplay(identity: DisplayIdentity(vendor: CGDisplayVendorNumber($0), product: CGDisplayModelNumber($0)),
                      builtin: CGDisplayIsBuiltin($0) != 0)
    }
    let details = ids.prefix(Int(count)).map {
        DisplayDetail(id: $0, vendor: CGDisplayVendorNumber($0), product: CGDisplayModelNumber($0),
                      serial: CGDisplaySerialNumber($0), builtin: CGDisplayIsBuiltin($0) != 0,
                      main: CGDisplayIsMain($0) != 0, asleep: CGDisplayIsAsleep($0) != 0,
                      mirrors: CGDisplayMirrorsDisplay($0))
    }
    return DisplayStatus(physicalExternalDisplay: hasPhysicalExternalDisplay(online: online, hardware: hardware), displays: details)
}
