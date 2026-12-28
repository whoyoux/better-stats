import AppKit
import BetterStatsCore
import ServiceManagement
import SwiftUI

/// The common look of all tabs.
private struct SettingsForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { content }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(width: 440)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct FooterText: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).foregroundStyle(.secondary).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GeneralSettings: View {
    @Bindable var preferences: Preferences
    let loginItem: LoginItem

    var body: some View {
        SettingsForm {
            Section {
                Toggle("Launch at login", isOn: Binding { loginItem.state == .on } set: { loginItem.setOn($0) })
                    .disabled(loginItem.state == .notInstalled || loginItem.state == .notAllowed)
                if loginItem.state == .notAllowed {
                    Button("Open Login Items in System Settings…") { SMAppService.openSystemSettingsLoginItems() }
                }
            } footer: {
                if let loginHint { FooterText(loginHint) }
            }
            Section {
                Picker("Refresh every", selection: $preferences.refreshSeconds) {
                    ForEach(Preferences.refreshChoices, id: \.self) { Text("\($0) seconds").tag($0) }
                }
                Toggle("Eco mode", isOn: $preferences.ecoMode)
            } footer: {
                FooterText("Eco mode refreshes every \(Preferences.ecoSeconds) seconds on battery and in Low Power Mode, to save energy.")
            }
            Section {
                Picker("Temperature unit", selection: $preferences.temperatureUnit) {
                    Text("Same as macOS (\(TemperatureUnit.system.unit.symbol))").tag(TemperatureUnit.system)
                    Text("Celsius (°C)").tag(TemperatureUnit.celsius)
                    Text("Fahrenheit (°F)").tag(TemperatureUnit.fahrenheit)
                }
            }
        }
        // The user may come back from System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in loginItem.refresh() }
    }

    private var loginHint: String? {
        switch loginItem.state {
        case .notInstalled: "Move Better Stats to the Applications folder to launch it at login."
        case .notAllowed: "Turned off in System Settings. Allow Better Stats there to launch it at login."
        case .off, .on: loginItem.problem.map { "macOS refused the change: \($0)" }
        }
    }
}

struct ModulesSettings: View {
    @Bindable var preferences: Preferences
    let hasBattery: Bool
    let readings: () -> Readings
    /// Modules that are on, but that macOS does not show.
    let crowdedOut: () -> Set<Module>
    /// Called with true while the previews are on screen.
    let showsPreviews: (Bool) -> Void

    var body: some View {
        SettingsForm {
            Section {
                Picker("Style", selection: $preferences.itemStyle) {
                    Text("Label").tag(ItemStyle.label)
                    Text("Icon").tag(ItemStyle.symbol)
                }
                .pickerStyle(.segmented)
            }
            Section {
                ForEach(Module.allCases.filter { $0 != .battery || hasBattery }, id: \.self) { row($0) }
            } footer: {
                FooterText("To change the order, hold ⌘ and drag an item in the menu bar.")
            }
        }
        .onAppear { showsPreviews(true) }
        .onDisappear { showsPreviews(false) }
    }

    private func row(_ module: Module) -> some View {
        let isOn = preferences.modules.contains(module)
        let mustStay = isOn && !preferences.canHide(module)
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(module.title)
                if isOn, crowdedOut().contains(module) {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                        Text("Hidden, because the menu bar is full")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            Spacer()
            ItemPreview(content: readings().item(for: module, style: preferences.itemStyle), widestText: module.widestText)
                .opacity(isOn ? 1 : 0.5)
                .accessibilityHidden(true)
            Toggle(module.title, isOn: Binding { isOn } set: { preferences.setVisible($0, module) })
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(mustStay)
                .help(mustStay ? "At least one module has to stay in the menu bar" : "")
                // On macOS 27 a switch with a hidden label has no action of its own for VoiceOver.
                .accessibilityAction { preferences.setVisible(!isOn, module) }
        }
        .frame(height: 26)
    }
}

/// The real menu bar item, drawn inside a window.
private struct ItemPreview: NSViewRepresentable {
    let content: ItemContent
    let widestText: ItemText

    func makeNSView(context: Context) -> ItemView { ItemView(content: content, widestText: widestText) }

    func updateNSView(_ view: ItemView, context: Context) { view.content = content }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ItemView, context: Context) -> CGSize? {
        CGSize(width: nsView.fittingWidth, height: 24)
    }
}

struct AlertsSettings: View {
    @Bindable var preferences: Preferences
    let hasBattery: Bool
    let areNotificationsDenied: () -> Bool
    let askForPermission: () -> Void
    /// Checks the permission again.
    let refresh: () -> Void

    var body: some View {
        SettingsForm {
            Section {
                Toggle("Color values that need attention", isOn: $preferences.colors)
                ForEach(Module.allCases.filter { $0 != .battery || hasBattery }, id: \.self) { module in
                    if let limits = preferences.limits[module] { row(module, limits) }
                }
                .disabled(!preferences.colors)
            } footer: {
                FooterText("RAM follows the memory pressure that macOS reports, because it is normal for RAM to be full.")
            }
            Section {
                ForEach(Alert.allCases.filter { $0 != .battery || hasBattery }, id: \.self) { alert in
                    Toggle(alert.condition, isOn: Binding { preferences.alerts.contains(alert) } set: {
                        preferences.setAlert($0, alert)
                        if $0 { askForPermission() }
                    })
                }
                if isBlocked {
                    Button("Open Notifications in System Settings…", action: Notifier.openSystemSettings)
                }
            } header: {
                Text("Notify me when")
            } footer: {
                FooterText(isBlocked
                    ? "Notifications from Better Stats are turned off in System Settings."
                    : "Once for each problem, and at most every 30 minutes.")
            }
        }
        // The user may come back from System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private var isBlocked: Bool { !preferences.alerts.isEmpty && areNotificationsDenied() }

    private func row(_ module: Module, _ limits: Limits) -> some View {
        HStack(spacing: 14) {
            Text(module.title)
            Spacer()
            limit(module, .warning, limits.warning, module.warningChoices(for: limits)) { Limits(warning: $0, critical: limits.critical) }
            limit(module, .critical, limits.critical, module.criticalChoices(for: limits)) { Limits(warning: limits.warning, critical: $0) }
        }
    }

    private func limit(
        _ module: Module, _ attention: Attention, _ value: Int, _ choices: [Int], change: @escaping (Int) -> Limits
    ) -> some View {
        HStack(spacing: 4) {
            Circle().fill(Color(nsColor: attention.color ?? .labelColor)).frame(width: 8, height: 8).accessibilityHidden(true)
            Picker("\(module.title), \(attention == .critical ? "red" : "orange")", selection: Binding { value } set: {
                preferences.setLimits(change($0), for: module)
            }) {
                ForEach(choices, id: \.self) { Text(name(of: $0, for: module)).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .frame(width: 72, alignment: .trailing)
        }
    }

    private func name(of limit: Int, for module: Module) -> String {
        module == .temperature ? Format.temperature(Double(limit), in: preferences.temperatureUnit.unit) : "\(limit)%"
    }
}

struct AboutSettings: View {
    private static let repository = "https://github.com/whoyoux/better-stats"

    let reset: () -> Void
    @State private var asksToReset = false

    var body: some View {
        SettingsForm {
            Section {
                HStack(spacing: 12) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Better Stats").font(.title2.weight(.semibold))
                        Text(Self.version).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
            }
            Section {
                link("Source code on GitHub", to: Self.repository)
                link("Look for a new version", to: Self.repository + "/releases")
            } footer: {
                FooterText("Better Stats never connects to the internet, so it does not look for updates by itself.")
            }
            Section {
                Button("Reset to Defaults…") { asksToReset = true }
                    .confirmationDialog("Reset all settings to their defaults?", isPresented: $asksToReset) {
                        Button("Reset", role: .destructive, action: reset)
                    } message: {
                        Text("Launch at login and the order of the items stay as they are.")
                    }
            }
        }
    }

    private func link(_ title: String, to address: String) -> some View {
        URL(string: address).map { Link(title, destination: $0) }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        guard let version = info?["CFBundleShortVersionString"] as? String else { return "Development build" }
        return "Version \(version) (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }
}
