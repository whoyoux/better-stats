import AppKit
import BetterStatsCore
import SwiftUI

/// Shows the panel of one module at a time under its menu bar item. The window and its views exist only while the
/// panel is open.
final class PanelController {
    private let monitor: Monitor
    private var window: PanelWindow?
    private var model: PanelModel?
    private var processRows = ProcessRows()
    private weak var item: StatusItemController?
    private var outsideClicks: Any?
    /// When a click on the panel's own item closed it. The same click also reaches the item, which must not open the panel
    /// again.
    private var closingClick: TimeInterval?
    /// The app that was in front before a panel opened without a click. It gets the keyboard back afterwards.
    private var previousApp: NSRunningApplication?

    init(monitor: Monitor) {
        self.monitor = monitor
    }

    func isOpen(for item: StatusItemController) -> Bool { self.item === item }

    /// Opens the panel of an item, or closes it if it is already open.
    func toggle(_ item: StatusItemController) {
        let wasOpen = isOpen(for: item) || isClosingClick(NSApp.currentEvent)
        let previousApp = previousApp
        close(returnsKeyboard: wasOpen)
        if !wasOpen {
            self.previousApp = previousApp
            open(item)
        }
    }

    /// - Parameter returnsKeyboard: brings back the app that was in front. Wrong when the user has just chosen something else.
    func close(returnsKeyboard: Bool = false) {
        guard let window else { return }
        self.window = nil
        model = nil
        processRows = ProcessRows()
        monitor.openPanel = nil
        item = nil
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        window.delegate = nil
        window.orderOut(nil)
        window.contentView = nil
        if returnsKeyboard, NSApp.isActive { previousApp?.activate(from: .current) }
        previousApp = nil
    }

    /// Shows the latest readings.
    func refresh() {
        guard let model, let module = item?.module else { return }
        let content = monitor.readings.panel(for: module)
        if model.content != content { model.content = content }
        let processes = monitor.readings.processes.map { $0.map { processRows.row(for: $0) } }
        if model.processes != processes { model.processes = processes }
    }

    private func open(_ item: StatusItemController) {
        let model = PanelModel(content: monitor.readings.panel(for: item.module), processMetric: item.module.processMetric)
        let view = PanelView(
            model: model,
            openActivityMonitor: { [weak self] in self?.openActivityMonitor() },
            openSettings: { [weak self] in self?.openSettings() },
            quit: { identity, method throws(ProcessQuitter.Failure) in
                try ProcessQuitter.quit(identity, method, quitApp: Self.quitApp)
            }
        )
        let window = PanelWindow(title: item.module.title, view: view) { [weak self] in self?.place(size: $0) }
        window.onEscape = { [weak self] in self?.close(returnsKeyboard: true) }
        window.onLeave = { [weak self] in self?.closeAfterClick() }
        self.window = window
        self.model = model
        self.item = item
        monitor.openPanel = item.module

        place(size: window.contentSize)
        if NSApp.currentEvent?.type != .leftMouseDown, !NSApp.isActive {
            // Opened with VoiceOver or from a notification. Without a click, macOS gives the keyboard only to an active app,
            // and Escape would not close the panel.
            previousApp = NSWorkspace.shared.frontmostApplication
            NSApp.activate()
        }
        window.makeKeyAndOrderFront(nil)
        // Clicks in other apps, on the desktop and on other apps' menu bar items.
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closeAfterClick()
        }
    }

    private func place(size: CGSize) {
        guard let window, let item, let itemFrame = item.frame, let screen = item.screen else { return }
        window.setFrame(PanelPlacement.frame(of: size, under: itemFrame, on: screen.visibleFrame), display: true)
    }

    private func closeAfterClick() {
        guard let item else { return }
        closingClick = item.frame?.contains(NSEvent.mouseLocation) == true ? ProcessInfo.processInfo.systemUptime : nil
        close()
    }

    private func isClosingClick(_ event: NSEvent?) -> Bool {
        defer { closingClick = nil }
        guard let closingClick, event?.type == .leftMouseDown else { return false }
        return ProcessInfo.processInfo.systemUptime - closingClick < 0.3
    }

    /// Asks an app to quit, as the Dock does. Helpers inside apps do not understand that request, so they get a signal.
    private static func quitApp(pid: pid_t, method: ProcessQuitter.Method) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy != .prohibited else { return false }
        return switch method {
        case .quit: app.terminate()
        case .forceQuit: app.forceTerminate()
        }
    }

    private func openSettings() {
        close()
        NSApp.sendAction(#selector(AppDelegate.showSettings), to: nil, from: nil)
    }

    private func openActivityMonitor() {
        close()
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }
}

/// A borderless window that takes the keyboard without making the app active, like a menu.
private final class PanelWindow: NSPanel, NSWindowDelegate {
    private static let cornerRadius: CGFloat = 12

    var onEscape: () -> Void = {}
    /// The user turned to another window.
    var onLeave: () -> Void = {}
    private let hosting: NSView

    var contentSize: CGSize { hosting.fittingSize }

    init(title: String, view: some View, onResize: @escaping (CGSize) -> Void) {
        hosting = NSHostingView(rootView: view.onGeometryChange(for: CGSize.self, of: \.size, action: onResize))
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        self.title = title
        delegate = self
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        level = .statusBar
        collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary, .moveToActiveSpace]
        animationBehavior = .utilityWindow
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true

        let background = NSVisualEffectView()
        background.material = .popover
        background.state = .active
        background.maskImage = Self.mask
        hosting.frame = background.bounds
        hosting.autoresizingMask = [.width, .height]
        background.addSubview(hosting)
        contentView = background
    }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) { onEscape() }

    func windowDidResignKey(_ notification: Notification) { onLeave() }

    /// Rounded corners, stretched to any size.
    private static var mask: NSImage {
        let side = 2 * cornerRadius + 1
        let image = NSImage(size: CGSize(width: side, height: side), flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: cornerRadius, left: cornerRadius, bottom: cornerRadius, right: cornerRadius)
        image.resizingMode = .stretch
        return image
    }
}
