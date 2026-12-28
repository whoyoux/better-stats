import Darwin
import Foundation

/// What a list of processes is sorted by.
public enum ProcessMetric: Sendable {
    case cpu, gpu, memory, disk

    /// Explains what the numbers mean, or which processes are missing.
    public var note: String? {
        switch self {
        case .cpu: "100% is one core"
        case .disk: "Your processes only"
        case .gpu, .memory: nil
        }
    }
}

public extension Module {
    /// Nil for modules whose panel has no list of processes.
    var processMetric: ProcessMetric? {
        switch self {
        case .cpu: .cpu
        case .gpu: .gpu
        case .ram: .memory
        case .ssd: .disk
        case .network, .temperature, .power, .battery: nil
        }
    }
}

/// One line in a list of processes.
public struct ProcessUse: Equatable, Sendable, Identifiable {
    public let id: pid_t
    /// Where the program is on the disk.
    public let path: String
    /// Finished text, for example "12%" or "1.2 GB".
    public let value: String
    /// Nil when the user may not quit the process.
    public let quittable: ProcessIdentity?

    /// The app the program belongs to. Helpers inside an app count as that app.
    public var appPath: String? {
        path.range(of: ".app/").map { String(path[..<$0.lowerBound]) + ".app" }
    }

    public var name: String { String(path.split(separator: "/").last ?? "") }
}

/// Finds the five processes that use the most of something. Runs only while a panel shows them.
public struct ProcessSampler: Sampler {
    static let count = 5

    private let metric: ProcessMetric
    private let accelerator = IORegistryEntry(service: "IOAccelerator")
    private var counters = ProcessCounters()
    /// Memory of processes of other users, which only `top` can read.
    private var othersMemory: [pid_t: UInt64] = [:]
    private var samplesUntilTop = 0

    public init(_ metric: ProcessMetric) {
        self.metric = metric
    }

    /// Nil until there are two samples to compare. An empty list means that nothing used it.
    public mutating func sample() -> [ProcessUse]? {
        switch metric {
        case .cpu:
            Self.readCPU().map { top($0, atLeast: 0.05) { Format.share($0 / 100) } }
        case .memory:
            top(memory(), atLeast: 1) { Format.memory(UInt64($0)) }
        case .gpu:
            counters.rates(of: gpuTimes()).map { top($0, atLeast: 500_000) { Format.share($0 / 1_000_000_000) } }
        case .disk:
            counters.rates(of: diskBytes()).map { top($0, atLeast: 500) { Format.rate($0) } }
        }
    }

    public mutating func reset() {
        counters = ProcessCounters()
    }

    /// - Parameter minimum: anything below it would be shown as zero.
    private func top(_ values: [(pid: pid_t, value: Double)], atLeast minimum: Double, format: (Double) -> String) -> [ProcessUse] {
        // Equal values keep their order from one sample to the next.
        let sorted = values.filter { $0.value >= minimum }.sorted { ($0.value, $1.pid) > ($1.value, $0.pid) }
        var list: [ProcessUse] = []
        for (pid, value) in sorted where list.count < Self.count {
            guard let path = Self.path(of: pid) else { continue }
            let quittable = ProcessQuitter.identity(ofQuittable: pid, path: path)
            list.append(ProcessUse(id: pid, path: path, value: format(value), quittable: quittable))
        }
        return list
    }

    /// Nil when the process has ended.
    private static func path(of pid: pid_t) -> String? {
        var path = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &path, UInt32(path.count))
        return length > 0 ? String(decoding: path.prefix(Int(length)), as: UTF8.self) : nil
    }

    private static func allPIDs() -> [pid_t] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        return Array(pids.prefix(Int(max(count, 0))))
    }

    // MARK: - CPU

    /// In percent of one core. `ps` may read all processes. An app may read only those of its user, so WindowServer and
    /// others would be missing.
    private static func readCPU() -> [(pid: pid_t, value: Double)]? {
        outputOfTool("/bin/ps", ["-Axo", "pid=,pcpu="]).map { parsePs(String(decoding: $0, as: UTF8.self)) }
    }

    static func parsePs(_ text: String) -> [(pid: pid_t, value: Double)] {
        text.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: " ")
            guard fields.count == 2, let pid = pid_t(fields[0]), let cpu = Double(fields[1]) else { return nil }
            return (pid, cpu)
        }
    }

    // MARK: - Memory

    /// The figure from Activity Monitor. `ps` has only the resident size, which was four times too low for WindowServer.
    private mutating func memory() -> [(pid: pid_t, value: Double)] {
        // One run of `top` takes 0.3 s of CPU time, and system processes change slowly.
        if samplesUntilTop == 0 {
            samplesUntilTop = 5
            let output = outputOfTool("/usr/bin/top", ["-l", "1", "-stats", "pid,mem"])
            othersMemory = output.map { Self.parseTop(String(decoding: $0, as: UTF8.self)) } ?? [:]
        }
        samplesUntilTop -= 1
        return Self.allPIDs().compactMap { pid in
            (ProcessResources(pid: pid)?.memory ?? othersMemory[pid]).map { (pid, Double($0)) }
        }
    }

    /// Reads lines like "407  471M", which follow a summary and a line that starts with "PID".
    static func parseTop(_ text: String) -> [pid_t: UInt64] {
        let units: [Character: UInt64] = ["B": 1, "K": 1 << 10, "M": 1 << 20, "G": 1 << 30, "T": 1 << 40]
        let lines = text.split(separator: "\n").drop { !$0.hasPrefix("PID") }.dropFirst()
        return lines.reduce(into: [:]) { memory, line in
            let fields = line.split(separator: " ")
            // A plus or minus after the unit means that the value is changing.
            guard fields.count == 2, let pid = pid_t(fields[0]), let number = UInt64(fields[1].prefix { $0.isNumber }),
                  let unit = fields[1].drop(while: \.isNumber).first.flatMap({ units[$0] }) else { return }
            memory[pid] = number * unit
        }
    }

    // MARK: - GPU

    /// Nanoseconds of GPU time by process.
    private func gpuTimes() -> [pid_t: UInt64] {
        var times: [pid_t: UInt64] = [:]
        for client in accelerator?.children(in: kIOServicePlane) ?? [] {
            guard let creator = client.property("IOUserClientCreator") as? String, let pid = Self.pid(fromCreator: creator),
                  let usage = client.property("AppUsage") as? [[String: Any]] else { continue }
            for entry in usage {
                times[pid, default: 0] += (entry["accumulatedGPUTime"] as? NSNumber)?.uint64Value ?? 0
            }
        }
        return times
    }

    /// The text looks like "pid 407, WindowServer".
    static func pid(fromCreator creator: String) -> pid_t? {
        guard creator.hasPrefix("pid ") else { return nil }
        return pid_t(creator.dropFirst(4).prefix { $0.isNumber })
    }

    // MARK: - SSD

    /// Bytes read and written by each of the user's processes.
    private func diskBytes() -> [pid_t: UInt64] {
        Self.allPIDs().reduce(into: [:]) { bytes, pid in
            if let resources = ProcessResources(pid: pid) { bytes[pid] = resources.diskBytes }
        }
    }
}

/// Turns a growing counter for each process into a rate per second.
struct ProcessCounters {
    private var previous: (counters: [pid_t: UInt64], time: ContinuousClock.Instant)?

    /// Nil for the first sample. Leaves out processes that just started and counters that went backwards.
    mutating func rates(of counters: [pid_t: UInt64], at time: ContinuousClock.Instant = .now) -> [(pid: pid_t, value: Double)]? {
        defer { previous = (counters, time) }
        guard let previous else { return nil }
        let seconds = previous.time.duration(to: time) / .seconds(1)
        guard seconds > 0 else { return nil }
        return counters.compactMap { pid, now in
            guard let before = previous.counters[pid], now >= before else { return nil }
            return (pid, Double(now - before) / seconds)
        }
    }
}

/// What the kernel counts for one process. Nil for processes of other users.
private struct ProcessResources {
    /// In bytes, as in Activity Monitor.
    let memory: UInt64
    let diskBytes: UInt64

    init?(pid: pid_t) {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        guard result == 0 else { return nil }
        memory = info.ri_phys_footprint
        diskBytes = info.ri_diskio_bytesread &+ info.ri_diskio_byteswritten
    }
}
