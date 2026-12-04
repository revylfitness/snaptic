import AppKit
import CoreGraphics
import CryptoKit
import IOKit

// Device data stays in memory. Match public CG values against a single on-board
// display controller with wired transport reported by the IORegistry. Not all
// drivers publish these properties; missing evidence is a denial, never a fallback.
struct ClockUnit: Hashable {
    let vendor: UInt32, model: UInt32, serial: UInt32
    init?(_ v: UInt32?, _ m: UInt32?, _ s: UInt32?) {
        guard let v, let m, let s, v != 0, m != 0, s != 0, s != UInt32.max else { return nil }
        (vendor, model, serial) = (v, m, s)
    }
    init?(_ id: CGDirectDisplayID) {
        self.init(CGDisplayVendorNumber(id), CGDisplayModelNumber(id), CGDisplaySerialNumber(id))
    }
    func token(_ salt: Data) -> String {
        var bytes = salt
        for var word in [vendor.bigEndian, model.bigEndian, serial.bigEndian] {
            withUnsafeBytes(of: &word) { bytes.append(contentsOf: $0) }
        }
        return SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
}

enum ClockTopology {
    struct Display {
        let id: CGDirectDisplayID, unit: ClockUnit?
        let builtin: Bool, active: Bool, asleep: Bool, mirrored: Bool
    }
    // The complete online list includes hardware mirror slaves missing from NSScreen.
    static func online() -> [CGDirectDisplayID]? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 64), n: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &n) == .success,
              n > 0, n < ids.count else { return nil }
        return Array(ids.prefix(Int(n)))
    }
    static func screenID(_ screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
    static func mirror(_ id: CGDirectDisplayID) -> Bool {
        CGDisplayIsInMirrorSet(id) != 0 || CGDisplayIsInHWMirrorSet(id) != 0 ||
            CGDisplayMirrorsDisplay(id) != kCGNullDirectDisplay
    }
    static func physicalWiredUnits(internalPanel: Bool = false) -> [ClockUnit]? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOMobileFramebufferShim"),
                                           &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var units: [ClockUnit] = []
        while case let node = IOIteratorNext(iterator), node != 0 {
            defer { IOObjectRelease(node) }
            var parent: io_registry_entry_t = 0
            guard IORegistryEntryGetParentEntry(node, kIOServicePlane, &parent) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(parent) }
            guard IOObjectConformsTo(parent, "AppleARMIODevice") != 0 else { continue }
            func dict(_ key: String) -> [String: Any]? {
                IORegistryEntryCreateCFProperty(node, key as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? [String: Any]
            }
            let expected = internalPanel ? ["eDP", "Embedded DisplayPort"] : ["DP", "HDMI", "DisplayPort", "Thunderbolt"]
            guard let wire = dict("Transport"), let up = wire["Upstream"] as? String,
                  let down = wire["Downstream"] as? String, expected.contains(up), expected.contains(down),
                  let product = dict("DisplayAttributes")?["ProductAttributes"] as? [String: Any],
                  let unit = ClockUnit((product["LegacyManufacturerID"] as? NSNumber)?.uint32Value,
                                  (product["ProductID"] as? NSNumber)?.uint32Value,
                                  (product["SerialNumber"] as? NSNumber)?.uint32Value) else { continue }
            units.append(unit)
        }
        return IOIteratorIsValid(iterator) != 0 ? units : nil
    }
    static func eligible(_ unit: ClockUnit?, onlineUnits: [ClockUnit], wired: [ClockUnit], mirrored: Bool) -> Bool {
        guard !mirrored, let unit else { return false }
        return onlineUnits.filter { $0 == unit }.count == 1 && wired.filter { $0 == unit }.count == 1
    }
    static func admitted() -> [CGDirectDisplayID: ClockUnit] {
        guard let ids = online(), let wired = physicalWiredUnits() else { return [:] }
        let displays = ids.map { id in
            Display(id: id, unit: ClockUnit(id), builtin: CGDisplayIsBuiltin(id) != 0,
                    active: CGDisplayIsActive(id) != 0, asleep: CGDisplayIsAsleep(id) != 0, mirrored: mirror(id))
        }
        return admitted(displays, wired: wired)
    }
    static func admitted(_ displays: [Display], wired: [ClockUnit]) -> [CGDirectDisplayID: ClockUnit] {
        let all = displays.compactMap(\.unit), anyMirror = displays.contains(where: \.mirrored)
        var result: [CGDirectDisplayID: ClockUnit] = [:]
        for d in displays where !d.builtin && d.active && !d.asleep {
            if eligible(d.unit, onlineUnits: all, wired: wired, mirrored: anyMirror) { result[d.id] = d.unit }
        }
        return result
    }
}
