import Foundation

public struct TemperatureReading: Equatable, Sendable {
    public struct Group: Equatable, Sendable {
        public let average: Double
        public let highest: Double
    }

    /// In °C. A group is nil when it has no sensor on this Mac, or while that part of the chip is switched off.
    public let cpu: Group?
    public let gpu: Group?
    public let ssd: Group?
    public let battery: Group?

    init(_ values: [(kind: TemperatureSensorKind, value: Double)]) {
        func group(_ kind: TemperatureSensorKind) -> Group? {
            let valid = values.filter { $0.kind == kind && kind.isValid($0.value) }.map(\.value)
            guard let highest = valid.max() else { return nil }
            return Group(average: valid.reduce(0, +) / Double(valid.count), highest: highest)
        }
        // The die sensors are less precise, but they exist when a new chip names its CPU sensors differently.
        cpu = group(.cpu) ?? group(.die)
        gpu = group(.gpu)
        ssd = group(.ssd)
        battery = group(.battery)
    }
}

enum TemperatureSensorKind: Sendable {
    case cpu, gpu, ssd, battery, die

    /// Nil for sensors the app has no use for. Names are listed in docs/DATA-SOURCES.md.
    init?(sensorName name: String) {
        let kinds: [(prefix: String, kind: Self)] = [
            ("pACC MTR", .cpu), ("eACC MTR", .cpu), ("GPU MTR", .gpu),
            ("NAND", .ssd), ("gas gauge battery", .battery), ("PMU tdie", .die), ("PMU2 tdie", .die),
        ]
        guard let kind = kinds.first(where: { name.hasPrefix($0.prefix) })?.kind else { return nil }
        self = kind
    }

    func isValid(_ value: Double) -> Bool {
        // Sensors inside the chip report exactly 30 while their part of it is switched off.
        if (self == .cpu || self == .gpu) && value == 30 { return false }
        return (10...120).contains(value)
    }
}

public struct TemperatureSampler: Sampler {
    private let sensors = HIDTemperatureSensors()

    public init() {}

    public func sample() -> TemperatureReading? {
        guard let sensors else { return nil }
        return TemperatureReading(sensors.read())
    }

    public func reset() {}
}

/// Temperature sensors of Apple Silicon Macs, through private functions of IOKit. They are looked up at run time, so
/// a macOS version without them only loses this one module.
private final class HIDTemperatureSensors {
    private typealias Create = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
    private typealias SetMatching = @convention(c) (CFTypeRef, CFDictionary) -> Int32
    private typealias CopyServices = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
    private typealias CopyProperty = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
    private typealias CopyEvent = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    private typealias FloatValue = @convention(c) (CFTypeRef, Int32) -> Double

    private static let temperatureEvent: Int64 = 15

    private let copyEvent: CopyEvent
    private let floatValue: FloatValue
    /// Has to stay alive for the sensors to work.
    private let client: CFTypeRef
    private let sensors: [(kind: TemperatureSensorKind, service: CFTypeRef)]

    init?() {
        guard let library = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW) else { return nil }
        func function<T>(_ name: String, as type: T.Type) -> T? {
            dlsym(library, name).map { unsafeBitCast($0, to: type) }
        }
        guard let create = function("IOHIDEventSystemClientCreate", as: Create.self),
              let setMatching = function("IOHIDEventSystemClientSetMatching", as: SetMatching.self),
              let copyServices = function("IOHIDEventSystemClientCopyServices", as: CopyServices.self),
              let copyProperty = function("IOHIDServiceClientCopyProperty", as: CopyProperty.self),
              let copyEvent = function("IOHIDServiceClientCopyEvent", as: CopyEvent.self),
              let floatValue = function("IOHIDEventGetFloatValue", as: FloatValue.self),
              let client = create(kCFAllocatorDefault)?.takeRetainedValue() else { return nil }
        self.copyEvent = copyEvent
        self.floatValue = floatValue
        self.client = client

        // Apple's own usage page for sensors, and the usage for temperature.
        _ = setMatching(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        let services = copyServices(client)?.takeRetainedValue() as? [AnyObject] ?? []
        sensors = services.compactMap { service in
            guard let name = copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String,
                  let kind = TemperatureSensorKind(sensorName: name) else { return nil }
            return (kind, service)
        }
        if sensors.isEmpty { return nil }
    }

    func read() -> [(kind: TemperatureSensorKind, value: Double)] {
        sensors.compactMap { sensor in
            guard let event = copyEvent(sensor.service, Self.temperatureEvent, 0, 0)?.takeRetainedValue() else { return nil }
            return (sensor.kind, floatValue(event, Int32(Self.temperatureEvent << 16)))
        }
    }
}
