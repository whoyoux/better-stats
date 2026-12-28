// Prints every hardware reading Better Stats needs, using the same calls the samplers will use.
// Reference code for docs/DATA-SOURCES.md, not part of the app.
//
//   swiftc -O scripts/probe-sources.swift -o /tmp/probe-sources && /tmp/probe-sources

import Foundation
import IOKit

func section(_ name: String, _ body: () -> Void) {
    print("\n\(name)")
    let start = DispatchTime.now().uptimeNanoseconds
    body()
    print(String(format: "  (%.2f ms)", Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6))
}

func forEachService(_ className: String, _ body: (io_registry_entry_t) -> Void) {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS else { return }
    defer { IOObjectRelease(iterator) }
    while case let entry = IOIteratorNext(iterator), entry != 0 {
        body(entry)
        IOObjectRelease(entry)
    }
}

func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
    IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
}

// MARK: - CPU

func cpuTicks() -> [(busy: UInt64, total: UInt64)] {
    var cores: natural_t = 0
    var info: processor_info_array_t?
    var count: mach_msg_type_number_t = 0
    guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cores, &info, &count) == KERN_SUCCESS, let info else { return [] }
    defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(count) * MemoryLayout<integer_t>.stride)) }
    return (0..<Int(cores)).map { core in
        let tick = { (state: Int32) in UInt64(UInt32(bitPattern: info[core * Int(CPU_STATE_MAX) + Int(state)])) }
        let busy = tick(CPU_STATE_USER) + tick(CPU_STATE_SYSTEM) + tick(CPU_STATE_NICE)
        return (busy, busy + tick(CPU_STATE_IDLE))
    }
}

section("CPU, per core over 1 s") {
    let before = cpuTicks()
    Thread.sleep(forTimeInterval: 1)
    let usage = zip(before, cpuTicks()).map { a, b in
        b.total > a.total ? 100 * Double(b.busy - a.busy) / Double(b.total - a.total) : 0
    }
    print("  " + usage.map { String(format: "%.0f%%", $0) }.joined(separator: " "))
}

// MARK: - Memory

section("RAM") {
    var stats = vm_statistics64()
    var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
    let result = withUnsafeMutablePointer(to: &stats) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
    }
    guard result == KERN_SUCCESS else { return print("  unavailable") }
    let gigabytes = { (pages: UInt64) in Double(pages) * Double(getpagesize()) / 1_073_741_824 }
    let app = gigabytes(UInt64(stats.internal_page_count) - UInt64(stats.purgeable_count))
    let wired = gigabytes(UInt64(stats.wire_count)), compressed = gigabytes(UInt64(stats.compressor_page_count))
    print(String(format: "  used %.2f GB = app %.2f + wired %.2f + compressed %.2f", app + wired + compressed, app, wired, compressed))

    var pressure: Int32 = 0, size = MemoryLayout<Int32>.size
    sysctlbyname("kern.memorystatus_vm_pressure_level", &pressure, &size, nil, 0)
    var swap = xsw_usage()
    size = MemoryLayout<xsw_usage>.size
    sysctlbyname("vm.swapusage", &swap, &size, nil, 0)
    print("  pressure \(pressure), swap \(swap.xsu_used / 1_048_576) MB")
}

// MARK: - GPU

section("GPU") {
    var time: [String: Int64] = [:]
    forEachService("IOAccelerator") { gpu in
        if let stats = property(gpu, "PerformanceStatistics") as? [String: Any] {
            print("  utilization \(stats["Device Utilization %"] ?? "–")%, memory \(stats["In use system memory"] ?? "–") bytes")
        }
        var children: io_iterator_t = 0
        IORegistryEntryGetChildIterator(gpu, "IOService", &children)
        defer { IOObjectRelease(children) }
        while case let client = IOIteratorNext(children), client != 0 {
            if let owner = property(client, "IOUserClientCreator") as? String, let usage = property(client, "AppUsage") as? [[String: Any]] {
                time[owner, default: 0] += usage.reduce(0) { $0 + (($1["accumulatedGPUTime"] as? Int64) ?? 0) }
            }
            IOObjectRelease(client)
        }
    }
    for (owner, value) in time.sorted(by: { $0.value > $1.value }).prefix(3) { print("  \(owner): \(value) ns in total") }
}

// MARK: - Disk

section("Disk") {
    var volume = statfs()
    if statfs("/System/Volumes/Data", &volume) == 0 {
        let block = UInt64(volume.f_bsize)
        print("  free \(UInt64(volume.f_bavail) * block / 1_000_000_000) of \(UInt64(volume.f_blocks) * block / 1_000_000_000) GB")
    }
    forEachService("IOBlockStorageDriver") { driver in
        guard let stats = property(driver, "Statistics") as? [String: Any] else { return }
        print("  read \(stats["Bytes (Read)"] ?? "–"), written \(stats["Bytes (Write)"] ?? "–") bytes since boot")
    }
}

// MARK: - Network

section("Network") {
    var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
    var length = 0
    guard sysctl(&mib, 6, nil, &length, nil, 0) == 0 else { return print("  unavailable") }
    var buffer = [UInt8](repeating: 0, count: length)
    guard sysctl(&mib, 6, &buffer, &length, nil, 0) == 0 else { return print("  unavailable") }
    buffer.withUnsafeBytes { bytes in
        var offset = 0
        while offset + MemoryLayout<if_msghdr>.size <= length {
            let header = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
            guard header.ifm_msglen > 0 else { break }
            if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= length {
                let data = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                if data.ifm_data.ifi_ibytes > 0, if_indextoname(UInt32(data.ifm_index), &name) != nil {
                    print("  \(String(cString: name)): in \(data.ifm_data.ifi_ibytes), out \(data.ifm_data.ifi_obytes) bytes")
                }
            }
            offset += Int(header.ifm_msglen)
        }
    }
}

// MARK: - Temperature (private HID symbols)

section("Temperature") {
    typealias Create = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
    typealias SetMatching = @convention(c) (CFTypeRef, CFDictionary) -> Int32
    typealias CopyServices = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
    typealias CopyProperty = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
    typealias CopyEvent = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    typealias FloatValue = @convention(c) (CFTypeRef, Int32) -> Double

    let library = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
    func symbol<T>(_ name: String, as type: T.Type) -> T? { dlsym(library, name).map { unsafeBitCast($0, to: type) } }
    guard let create = symbol("IOHIDEventSystemClientCreate", as: Create.self),
          let setMatching = symbol("IOHIDEventSystemClientSetMatching", as: SetMatching.self),
          let copyServices = symbol("IOHIDEventSystemClientCopyServices", as: CopyServices.self),
          let copyProperty = symbol("IOHIDServiceClientCopyProperty", as: CopyProperty.self),
          let copyEvent = symbol("IOHIDServiceClientCopyEvent", as: CopyEvent.self),
          let floatValue = symbol("IOHIDEventGetFloatValue", as: FloatValue.self),
          let client = create(nil)?.takeRetainedValue() else { return print("  unavailable") }

    let temperatureEvent: Int64 = 15
    _ = setMatching(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
    var groups: [String: [Double]] = [:]
    for service in (copyServices(client)?.takeRetainedValue() as? [AnyObject]) ?? [] {
        guard let name = copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String,
              let event = copyEvent(service, temperatureEvent, 0, 0)?.takeRetainedValue() else { continue }
        let value = floatValue(event, Int32(temperatureEvent << 16))
        for prefix in ["pACC MTR", "eACC MTR", "GPU MTR", "NAND", "PMU tdie", "gas gauge battery"] where name.hasPrefix(prefix) && (10...120).contains(value) {
            groups[prefix, default: []].append(value)
        }
    }
    for (name, values) in groups.sorted(by: { $0.key < $1.key }) {
        print(String(format: "  %@: average %.1f, highest %.1f °C (%d sensors)", name, values.reduce(0, +) / Double(values.count), values.max()!, values.count))
    }
}

// MARK: - Power (SMC)

/// Minimal AppleSMC client. The kernel expects an 80-byte struct; offsets: key 0, size 28, type 32, result 40,
/// command 42, index 44, data 48.
func smcFloat(_ key: String) -> Float? {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
    guard service != 0 else { return nil }
    defer { IOObjectRelease(service) }
    var connection: io_connect_t = 0
    guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
    defer { IOServiceClose(connection) }

    let code = { (text: String) in text.utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) } }
    func call(command: UInt8, size: UInt32) -> [UInt8]? {
        var input = [UInt8](repeating: 0, count: 80), output = input, outputSize = 80
        input.withUnsafeMutableBytes {
            $0.storeBytes(of: code(key), toByteOffset: 0, as: UInt32.self)
            $0.storeBytes(of: size, toByteOffset: 28, as: UInt32.self)
            $0.storeBytes(of: command, toByteOffset: 42, as: UInt8.self)
        }
        guard IOConnectCallStructMethod(connection, 2, &input, 80, &output, &outputSize) == KERN_SUCCESS, output[40] == 0 else { return nil }
        return output
    }
    func load(_ bytes: [UInt8], _ offset: Int) -> UInt32 { bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) } }

    guard let info = call(command: 9, size: 0), load(info, 28) == 4, load(info, 32) == code("flt "),
          let value = call(command: 5, size: 4) else { return nil }
    return Float(bitPattern: load(value, 48))
}

section("Power") {
    for (key, name) in [("PSTR", "system"), ("PDTR", "adapter")] {
        print("  \(name): " + (smcFloat(key).map { String(format: "%.1f W", $0) } ?? "–"))
    }
}

// MARK: - Battery

section("Battery") {
    forEachService("AppleSmartBattery") { battery in
        let data = property(battery, "BatteryData") as? [String: Any] ?? [:]
        for key in ["CurrentCapacity", "CycleCount", "IsCharging", "TimeRemaining", "Amperage", "Voltage", "DesignCapacity", "NominalChargeCapacity"] {
            print("  \(key): \(property(battery, key) ?? data[key] ?? "–")")
        }
    }
}
