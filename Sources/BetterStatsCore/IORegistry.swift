import Foundation
import IOKit

/// Holds one entry of the I/O Registry and releases it when done.
final class IORegistryEntry {
    let object: io_registry_entry_t

    /// Takes over the caller's reference.
    init?(owning object: io_registry_entry_t) {
        guard object != 0 else { return nil }
        self.object = object
    }

    /// The first service of a class.
    convenience init?(service className: String) {
        self.init(owning: IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(className)))
    }

    convenience init?(path: String) {
        self.init(owning: IORegistryEntryFromPath(kIOMainPortDefault, path))
    }

    deinit { IOObjectRelease(object) }

    static func services(_ className: String) -> [IORegistryEntry] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS else { return [] }
        return entries(from: iterator)
    }

    func children(in plane: String) -> [IORegistryEntry] {
        var iterator: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(object, plane, &iterator) == KERN_SUCCESS else { return [] }
        return Self.entries(from: iterator)
    }

    /// Takes over the caller's reference.
    private static func entries(from iterator: io_iterator_t) -> [IORegistryEntry] {
        defer { IOObjectRelease(iterator) }
        var entries: [IORegistryEntry] = []
        while let entry = IORegistryEntry(owning: IOIteratorNext(iterator)) { entries.append(entry) }
        return entries
    }

    func property(_ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(object, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    func dictionary(_ key: String) -> [String: Any]? { property(key) as? [String: Any] }

    /// Some drivers store negative numbers as huge positive ones. This gives the negative number back.
    func number(_ key: String) -> Int64? { (property(key) as? NSNumber)?.int64Value }

    /// Also looks in the devices this one is attached to.
    func inheritedDictionary(_ key: String) -> [String: Any]? {
        let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        return IORegistryEntrySearchCFProperty(object, kIOServicePlane, key as CFString, kCFAllocatorDefault, options) as? [String: Any]
    }
}
