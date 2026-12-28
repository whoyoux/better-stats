import Foundation
import IOKit.ps

/// Tells when the Mac should save energy: on battery or in Low Power Mode. macOS reports both, so there is nothing to poll.
@MainActor public final class EnergyMonitor {
    private let onChange: () -> Void
    private var source: CFRunLoopSource?
    private var lowPowerMode: (any NSObjectProtocol)?

    public static var isSavingEnergy: Bool {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let isOnBattery = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? != kIOPMACPowerKey
        return isOnBattery || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    /// - Parameter onChange: called when one of the two may have changed.
    public init(onChange: @escaping () -> Void) {
        self.onChange = onChange
        let context = Unmanaged.passUnretained(self).toOpaque()
        // Unlike the notification for the battery panel, this one is silent while only the charge changes.
        source = IOPSCreateLimitedPowerNotification({ context in
            guard let context else { return }
            let monitor = Unmanaged<EnergyMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.onChange() }
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode) }
        lowPowerMode = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onChange() }
        }
    }

    isolated deinit {
        if let source { CFRunLoopSourceInvalidate(source) }
        if let lowPowerMode { NotificationCenter.default.removeObserver(lowPowerMode) }
    }
}
