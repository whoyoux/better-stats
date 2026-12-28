import AppKit
import BetterStatsCore
import SwiftUI
import UniformTypeIdentifiers

/// A process with its name and icon, ready to draw.
struct ProcessRow: Equatable, Identifiable {
    let process: ProcessUse
    let name: String
    let icon: NSImage

    var id: pid_t { process.id }
}

/// Looks up names and icons once for each process. Lives as long as the panel, so the icons do not stay in memory.
struct ProcessRows {
    private var names: [pid_t: (path: String, name: String)] = [:]
    private var icons: [String: NSImage] = [:]

    mutating func row(for process: ProcessUse) -> ProcessRow {
        ProcessRow(process: process, name: name(of: process), icon: icon(of: process))
    }

    /// The name an app shows in the Dock, or the name of the program.
    private mutating func name(of process: ProcessUse) -> String {
        if let known = names[process.id], known.path == process.path { return known.name }
        let app = NSRunningApplication(processIdentifier: process.id)
        let name = app?.localizedName ?? process.name
        names[process.id] = (process.path, name)
        return name
    }

    private mutating func icon(of process: ProcessUse) -> NSImage {
        let key = process.appPath ?? ""
        if let known = icons[key] { return known }
        let icon = process.appPath.map(NSWorkspace.shared.icon(forFile:)) ?? NSWorkspace.shared.icon(for: .unixExecutable)
        let small = Self.small(icon)
        icons[key] = small
        return small
    }

    /// A bitmap of just the size that is needed. The original holds every size up to 1024 pixels.
    private static func small(_ icon: NSImage) -> NSImage {
        let size = CGSize(width: ProcessListView.iconSize, height: ProcessListView.iconSize)
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return icon }
        bitmap.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        icon.draw(in: CGRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: size)
        image.addRepresentation(bitmap)
        return image
    }
}

/// Quitting a process always takes two steps.
enum QuitStep: Equatable {
    case list
    case confirm(ProcessRow)
    case failed(ProcessRow)
}

/// The processes that use the most, below the details of a panel. A question about quitting one takes the place of the
/// list, because a separate window would close the panel.
struct ProcessListView: View {
    static let iconSize: CGFloat = 16
    /// Rows touch each other, so the quit button does not blink while the pointer moves over the list.
    private static let rowHeight: CGFloat = 21

    @Bindable var model: PanelModel
    let metric: ProcessMetric
    let quit: (ProcessIdentity, ProcessQuitter.Method) throws(ProcessQuitter.Failure) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Top processes").font(.subheadline.weight(.semibold))
                Spacer()
                if let note = metric.note { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
            Group {
                switch model.quitStep {
                case .list: list
                case .confirm(let row): confirmation(row)
                case .failed(let row): failure(row)
                }
            }
            // Always room for five, so the panel does not change its height while someone is reading it.
            .frame(maxWidth: .infinity, minHeight: 5 * Self.rowHeight, alignment: .topLeading)
        }
    }

    // MARK: - List

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(model.processes ?? []) { row($0) }
            if model.processes?.isEmpty == true {
                Text("Nothing right now").font(.callout).foregroundStyle(.secondary).padding(.top, 30)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func row(_ row: ProcessRow) -> some View {
        let canQuit = row.process.quittable != nil
        return HStack(spacing: 6) {
            Image(nsImage: row.icon).accessibilityHidden(true)
            Text(row.name).truncationMode(.middle)
            Spacer()
            Text(row.process.value).monospacedDigit().layoutPriority(1)
            if canQuit, model.hoveredProcess == row.id {
                Button("Quit \(row.name)", systemImage: "xmark.circle.fill") { model.quitStep = .confirm(row) }
                    .buttonStyle(.plain)
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
                    .help("Quit \(row.name)…")
            }
        }
        .font(.callout)
        .lineLimit(1)
        .frame(height: Self.rowHeight)
        .contentShape(.rect)
        .onHover { isInside in
            if isInside { model.hoveredProcess = row.id } else if model.hoveredProcess == row.id { model.hoveredProcess = nil }
        }
        .accessibilityElement(children: .combine)
        .accessibilityActions {
            if canQuit { Button("Quit") { model.quitStep = .confirm(row) } }
        }
    }

    // MARK: - Quitting

    private func confirmation(_ row: ProcessRow) -> some View {
        question(row, title: "Quit “\(row.name)”?", text: "Force Quit ends it at once, and unsaved changes are lost.") {
            Button("Cancel") { model.quitStep = .list }.keyboardShortcut(.cancelAction)
            Spacer()
            Button("Force Quit") { end(row, .forceQuit) }
            Button("Quit") { end(row, .quit) }.buttonStyle(.borderedProminent)
        }
    }

    private func failure(_ row: ProcessRow) -> some View {
        question(row, title: "“\(row.name)” is still running", text: "macOS did not allow Better Stats to quit it.") {
            Spacer()
            Button("OK") { model.quitStep = .list }.keyboardShortcut(.cancelAction)
        }
    }

    private func question(_ row: ProcessRow, title: String, text: String, @ViewBuilder buttons: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(nsImage: row.icon).accessibilityHidden(true)
                Text(title).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
            }
            Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: 6, content: buttons)
        }
    }

    private func end(_ row: ProcessRow, _ method: ProcessQuitter.Method) {
        guard let identity = row.process.quittable else { return }
        do {
            try quit(identity, method)
            model.quitStep = .list
        } catch {
            // A process that has already ended needs no message.
            model.quitStep = error == .ended ? .list : .failed(row)
        }
    }
}
