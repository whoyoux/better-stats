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
                Picker("Temperature", selection: $preferences.temperatureUnit) {
                    Text("Same as macOS").tag(TemperatureUnit.system)
                    Text("Celsius").tag(TemperatureUnit.celsius)
                    Text("Fahrenheit").tag(TemperatureUnit.fahrenheit)
                }
            } footer: {
                FooterText("A longer interval uses less energy.")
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
    let text: (Module) -> ItemText
    let symbol: (Module) -> String?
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
            ItemPreview(module: module, text: text(module), symbol: symbol(module), style: preferences.itemStyle)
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
    let module: Module
    let text: ItemText
    let symbol: String?
    let style: ItemStyle

    private var content: ItemContent {
        ItemContent(label: module.label, symbol: symbol ?? module.symbol, text: text, style: style)
    }

    func makeNSView(context: Context) -> ItemView { ItemView(content: content, widestText: module.widestText) }

    func updateNSView(_ view: ItemView, context: Context) { view.content = content }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ItemView, context: Context) -> CGSize? {
        CGSize(width: nsView.fittingWidth, height: 24)
    }
}

struct AboutSettings: View {
    private static let repository = "https://github.com/whoyoux/better-stats"

    let reset: () -> Void
    @State private var asksToReset = false

    var body: some View {
        SettingsForm {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Better Stats").font(.title2.weight(.semibold))
                    Text(Self.version).foregroundStyle(.secondary).textSelection(.enabled)
                }
                .padding(.vertical, 4)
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
