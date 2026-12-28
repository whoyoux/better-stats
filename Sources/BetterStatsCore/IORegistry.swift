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

    deinit { IOObjectRelease(object) }

    static func services(_ className: String) -> [IORegistryEntry] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var entries: [IORegistryEntry] = []
        while let entry = IORegistryEntry(owning: IOIteratorNext(iterator)) { entries.append(entry) }
        return entries
    }

    func dictionary(_ key: String) -> [String: Any]? {
        IORegistryEntryCreateCFProperty(object, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any]
    }

    /// Also looks in the devices this one is attached to.
    func inheritedDictionary(_ key: String) -> [String: Any]? {
        let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        return IORegistryEntrySearchCFProperty(object, kIOServicePlane, key as CFString, kCFAllocatorDefault, options) as? [String: Any]
    }
}
