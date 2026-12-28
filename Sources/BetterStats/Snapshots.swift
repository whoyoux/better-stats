#if DEBUG
import AppKit
@testable import BetterStatsCore
import ServiceManagement
import SwiftUI

/// Draws every panel and Settings tab into PNG files with made-up readings, to look at the interface without recording the screen:
/// `swift run BetterStats -snapshot build/snapshots`
enum Snapshots {
    static func write(to folder: String) throws {
        let folder = URL(filePath: folder, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            func draw(_ model: PanelModel, _ file: String) throws {
                let view = PanelView(model: model, openActivityMonitor: {}, openSettings: {}, quit: { _, _ in })
                try png(of: view, appearance: appearance).write(to: folder.appending(path: "\(file)-\(name).png"))
            }
            for module in Module.allCases {
                let model = PanelModel(content: Readings.sample.panel(for: module), processMetric: module.processMetric)
                model.processes = module.processMetric.map(sampleProcesses)
                try draw(model, module.rawValue)
                guard module == .gpu, let process = model.processes?.first else { continue }
                model.hoveredProcess = process.id
                try draw(model, "quit-1-hover")
                model.quitStep = .confirm(process)
                try draw(model, "quit-2-confirm")
                model.quitStep = .failed(process)
                try draw(model, "quit-3-failed")
                model.quitStep = .list
                model.processes = []
                try draw(model, "no-processes")
            }

            func draw(_ tab: some View, _ file: String) throws {
                try png(of: tab, appearance: appearance).write(to: folder.appending(path: "\(file)-\(name).png"))
            }
            let preferences = Preferences(defaults: UserDefaults(suiteName: "BetterStatsSnapshots") ?? .standard)
            for attention in [Attention.warning, .critical] {
                var content = Readings.sample.panel(for: .cpu)
                content.value = .value(attention == .critical ? "97%" : "86%")
                content.attention = attention
                try draw(PanelModel(content: content, processMetric: nil), "attention-\(attention)")
            }
            for style in ItemStyle.allCases {
                preferences.itemStyle = style
                preferences.setVisible(true, .network)
                var readings = Readings.sample
                // Shows both colours in the previews.
                readings.limits = [.ssd: Limits(warning: 70, critical: 95), .temperature: Limits(warning: 40, critical: 45)]
                try draw(ModulesSettings(
                    preferences: preferences, hasBattery: true, readings: { readings },
                    crowdedOut: { [.cpu] }, showsPreviews: { _ in }
                ), "settings-modules-\(style.rawValue)")
                preferences.reset()
            }
            let states: [(String, SMAppService.Status, Bool)] = [
                ("general", .enabled, true), ("general-not-allowed", .requiresApproval, true), ("general-not-installed", .notFound, false),
            ]
            for (file, status, isInstalled) in states {
                let loginItem = LoginItem(service: SampleLoginService(status: status), isInstalled: isInstalled)
                loginItem.refresh()
                try draw(GeneralSettings(preferences: preferences, loginItem: loginItem), "settings-\(file)")
            }
            for isDenied in [false, true] {
                preferences.setAlert(isDenied, .cpu)
                preferences.temperatureUnit = isDenied ? .fahrenheit : .celsius
                try draw(AlertsSettings(
                    preferences: preferences, hasBattery: true, areNotificationsDenied: { isDenied }, askForPermission: {}, refresh: {}
                ), isDenied ? "settings-alerts-denied" : "settings-alerts")
            }
            preferences.reset()
            try draw(AboutSettings(reset: {}), "settings-about")
        }
    }

    private static func sampleProcesses(for metric: ProcessMetric) -> [ProcessRow] {
        let values = switch metric {
        case .cpu: ["112%", "41%", "9.6%", "4.0%", "1.2%"]
        case .gpu: ["21%", "8.4%", "0.6%"]
        case .memory: ["2.4 GB", "1.1 GB", "870 MB", "412 MB", "96 MB"]
        case .disk: ["1.1 MB/s", "84 KB/s"]
        }
        let paths = [
            "/System/Applications/Mail.app/Contents/MacOS/Mail", "/System/Library/PrivateFrameworks/SkyLight.framework/WindowServer",
            "/System/Applications/Music.app/Contents/MacOS/Music",
            "/Applications/A Browser.app/Contents/Helpers/A Browser Helper With A Long Name (Renderer)", "/usr/libexec/logd",
        ]
        var rows = ProcessRows()
        return zip(values, paths).enumerated().map { index, process in
            let id = pid_t(900_000 + index)
            let quittable = ProcessIdentity(pid: id, userID: 501, startTime: 0)
            return rows.row(for: ProcessUse(id: id, path: process.1, value: process.0, quittable: quittable))
        }
    }

    private static func png(of view: some View, appearance: NSAppearance.Name) throws -> Data {
        // The system material shows what is behind the window, so a plain background stands in for it.
        let hosting = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: hosting.fittingSize), styleMask: .borderless, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()

        let scale = 2
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(hosting.bounds.width) * scale, pixelsHigh: Int(hosting.bounds.height) * scale,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ) else { throw CocoaError(.fileWriteUnknown) }
        bitmap.size = hosting.bounds.size
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}

private struct SampleLoginService: LoginService {
    let status: SMAppService.Status
    func register() {}
    func unregister() {}
}

private extension Readings {
    static var sample: Readings {
        var readings = Readings(temperatureUnit: .celsius)
        /// A smooth, repeatable curve between 0 and 1.
        func wave(_ index: Int, _ speed: Double) -> Double {
            (sin(Double(index) * speed) + sin(Double(index) * speed * 2.7 + 1)) / 4 + 0.5
        }
        for index in 0..<History.defaultCapacity {
            let cores = [0.31, 0.24, 0.18, 0.12, 0.62, 0.35, 0.08, 0].map { $0 * (0.4 + wave(index, 0.35)) }
            readings.cpu = CPUUsage(
                from: cores.map { _ in CPUTicks() },
                to: cores.map { CPUTicks(user: UInt32($0 * 650), system: UInt32($0 * 350), idle: UInt32((1 - $0) * 1000)) }
            )
            readings.gpu = GPUUsage(statistics: [
                "Device Utilization %": Int(wave(index, 0.2) * 60), "In use system memory": 912_000_000,
            ])
            readings.ram = MemoryUsage(
                app: 5_900_000_000 + UInt64(wave(index, 0.05) * 900_000_000), wired: 1_800_000_000, compressed: 2_600_000_000,
                total: 17_179_869_184, swapUsed: 1_300_000_000, pressure: .normal
            )
            readings.network = NetworkActivity(
                interface: "en0", download: pow(wave(index, 0.25), 3) * 9_000_000, upload: pow(wave(index, 0.4), 3) * 1_600_000,
                totalDownload: 1_240_000_000, totalUpload: 84_000_000
            )
            readings.temperature = TemperatureReading([
                (.cpu, 44 + wave(index, 0.1) * 12), (.cpu, 50 + wave(index, 0.1) * 14), (.gpu, 43.4), (.ssd, 36.2), (.battery, 31.1),
            ])
            readings.power = PowerReading(system: 6 + wave(index, 0.3) * 9, adapter: 28.4)
        }
        readings.ssd = DiskSpace(free: 118_300_000_000, total: 494_384_795_648)
        readings.battery = BatteryReading(powerSource: [
            "Type": "InternalBattery", "Current Capacity": 74, "Max Capacity": 100, "Is Charging": false,
            "Power Source State": "Battery Power", "Time to Empty": 412,
        ])
        readings.cpuDetails = CPUDetails(loadAverages: [2.1, 1.92, 1.75], clusters: [
            CoreCluster(name: "Performance", cores: [4, 5, 6, 7]), CoreCluster(name: "Efficiency", cores: [0, 1, 2, 3]),
        ])
        readings.diskActivity = DiskActivity(read: 1_240_000, written: 84_000)
        readings.networkDetails = NetworkDetails(connection: "Wi-Fi", address: "192.168.1.24")
        readings.batteryDetails = BatteryDetails(health: "94%", cycles: 119, power: -8.24)
        return readings
    }
}
#endif
