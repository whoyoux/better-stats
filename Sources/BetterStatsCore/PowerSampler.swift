import IOKit

public struct PowerReading: Equatable, Sendable {
    /// In watts, for the whole Mac.
    public let system: Double
    /// In watts. Nil when no power adapter is delivering anything.
    public let adapter: Double?
}

public struct PowerSampler: Sampler {
    private let smc = SMC()

    public init() {}

    public func sample() -> PowerReading? {
        guard let system = smc?.float("PSTR"), system > 0 else { return nil }
        return PowerReading(system: Double(system), adapter: smc?.float("PDTR").flatMap { $0 > 0 ? Double($0) : nil })
    }

    public func reset() {}
}

/// Reads values from the System Management Controller.
final class SMC {
    private enum Command: UInt8 {
        case readValue = 5, readKeyInfo = 9
    }

    /// Layout of the 80-byte structure the driver expects.
    private enum Offset {
        static let key = 0, size = 28, type = 32, result = 40, command = 42, value = 48, end = 80
    }

    private var connection: io_connect_t = 0
    /// Keys that exist and hold a 4-byte float. Checked once each.
    private var isFloat: [String: Bool] = [:]

    init?() {
        guard let service = IORegistryEntry(service: "AppleSMC"),
              IOServiceOpen(service.object, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
    }

    deinit { IOServiceClose(connection) }

    func float(_ key: String) -> Float? {
        if isFloat[key] == nil {
            let info = call(.readKeyInfo, key: key, size: 0)
            isFloat[key] = info.map { Self.load($0, Offset.size) == 4 && Self.load($0, Offset.type) == Self.code("flt ") } ?? false
        }
        guard isFloat[key] == true, let output = call(.readValue, key: key, size: 4) else { return nil }
        let value = Float(bitPattern: Self.load(output, Offset.value))
        return value.isFinite ? value : nil
    }

    private func call(_ command: Command, key: String, size: UInt32) -> [UInt8]? {
        var input = [UInt8](repeating: 0, count: Offset.end)
        input.withUnsafeMutableBytes {
            $0.storeBytes(of: Self.code(key), toByteOffset: Offset.key, as: UInt32.self)
            $0.storeBytes(of: size, toByteOffset: Offset.size, as: UInt32.self)
            $0.storeBytes(of: command.rawValue, toByteOffset: Offset.command, as: UInt8.self)
        }
        var output = [UInt8](repeating: 0, count: Offset.end)
        var outputSize = output.count
        let structMethod: UInt32 = 2
        guard IOConnectCallStructMethod(connection, structMethod, input, input.count, &output, &outputSize) == KERN_SUCCESS,
              output[Offset.result] == 0 else { return nil }
        return output
    }

    private static func load(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }

    /// Four characters packed into a number.
    private static func code(_ text: String) -> UInt32 {
        text.utf8.reduce(0) { $0 << 8 | UInt32($1) }
    }
}
