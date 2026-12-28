import Foundation

/// What the user can be notified about.
public enum Alert: String, CaseIterable, Sendable {
    case cpu, ssd, heat, battery

    /// Has to be read for the alert even while it is hidden. Nil for heat, which macOS reports by itself.
    public var module: Module? {
        switch self {
        case .cpu: .cpu
        case .ssd: .ssd
        case .heat: nil
        case .battery: .battery
        }
    }

    /// Completes "Notify me when…".
    public var condition: String {
        switch self {
        case .cpu: "CPU stays at \(Self.busyCPU)% or more for a minute"
        case .ssd: "SSD is \(Self.fullSSD)% full"
        case .heat: "The Mac slows down because of heat"
        case .battery: "Battery drops to \(Self.lowBattery)%"
        }
    }

    /// How long the condition has to last. A second less than a minute, because readings may come slightly early.
    var duration: Duration { self == .cpu ? .seconds(59) : .zero }

    private static let busyCPU = 90
    private static let fullSSD = 95
    private static let lowBattery = 20

    /// Nil while there is nothing to notify about.
    func message(for readings: Readings, thermalState: ProcessInfo.ThermalState) -> AlertMessage? {
        switch self {
        case .cpu:
            guard let load = readings.cpu?.total, load >= Double(Self.busyCPU) / 100 else { return nil }
            return AlertMessage(title: "The CPU is very busy", body: "It has been at \(Self.busyCPU)% or more for a minute.")
        case .ssd:
            guard let ssd = readings.ssd, ssd.usedFraction >= Double(Self.fullSSD) / 100 else { return nil }
            return AlertMessage(title: "The SSD is almost full", body: "Only \(Format.storage(ssd.free)) is free.")
        case .heat:
            guard thermalState == .serious || thermalState == .critical else { return nil }
            return AlertMessage(title: "Your Mac is hot", body: "macOS slows it down until it cools.")
        case .battery:
            guard let battery = readings.battery, !battery.isPluggedIn, battery.charge <= Double(Self.lowBattery) / 100 else { return nil }
            let time = battery.minutesLeft.map { ", about \(Format.duration(minutes: $0)) hours" } ?? ""
            return AlertMessage(title: "The battery is low", body: "\(Format.percent(battery.charge)) is left\(time).")
        }
    }
}

public struct AlertMessage: Equatable, Sendable {
    public let title: String
    public let body: String
}

/// Decides when to notify, so that one problem does not cause a stream of notifications.
public struct AlertWatcher: Sendable {
    private struct State {
        /// When the current problem started.
        var start: ContinuousClock.Instant
        var isReported = false
    }

    private static let cooldown = Duration.seconds(30 * 60)
    /// Readings stop while the Mac sleeps, and what happened meanwhile is not known.
    private static let longestGap = Duration.seconds(30)

    private var problems: [Alert: State] = [:]
    private var lastChecks: [Alert: ContinuousClock.Instant] = [:]
    private var lastReports: [Alert: ContinuousClock.Instant] = [:]

    public init() {}

    /// Returns the message when it is time to show it: once for each problem, and at most every 30 minutes.
    public mutating func check(
        _ alert: Alert, _ readings: Readings, thermalState: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState,
        now: ContinuousClock.Instant = .now
    ) -> AlertMessage? {
        let previousCheck = lastChecks[alert].flatMap { now - $0 <= Self.longestGap ? $0 : nil }
        lastChecks[alert] = now
        guard let message = alert.message(for: readings, thermalState: thermalState) else {
            problems[alert] = nil
            return nil
        }
        // A reading is an average since the one before it, so the problem has lasted since then.
        var problem = problems[alert] ?? State(start: previousCheck ?? now)
        if previousCheck == nil { problem.start = now }
        defer { problems[alert] = problem }

        let isCool = lastReports[alert].map { now - $0 >= Self.cooldown } ?? true
        guard !problem.isReported, isCool, now - problem.start >= alert.duration else { return nil }
        problem.isReported = true
        lastReports[alert] = now
        return message
    }

    /// Starts again for an alert that is turned off and on, or that the user could not see.
    public mutating func forget(_ alert: Alert) {
        problems[alert] = nil
        lastReports[alert] = nil
    }
}
