import Foundation
import CoreGraphics
import IOKit

struct DisplayStatus: Codable { let physicalExternalDisplay: Bool }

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
    return DisplayStatus(physicalExternalDisplay: hasPhysicalExternalDisplay(online: online, hardware: hardware))
}
