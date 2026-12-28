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

/// The processes that use the most, below the details of a panel.
struct ProcessListView: View {
    static let iconSize: CGFloat = 16
    private static let spacing: CGFloat = 5

    let metric: ProcessMetric
    let processes: [ProcessRow]?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Top processes").font(.subheadline.weight(.semibold))
                Spacer()
                if let note = metric.note { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
            VStack(spacing: Self.spacing) {
                ForEach(processes ?? []) { row($0) }
            }
            .frame(maxWidth: .infinity, minHeight: Self.listHeight, alignment: .top)
            .overlay {
                if processes?.isEmpty == true { Text("Nothing right now").font(.callout).foregroundStyle(.secondary) }
            }
        }
    }

    /// Always room for five, so the panel does not change its height while someone is reading it.
    private static var listHeight: CGFloat { 5 * iconSize + 4 * spacing }

    private func row(_ row: ProcessRow) -> some View {
        HStack(spacing: 6) {
            Image(nsImage: row.icon).accessibilityHidden(true)
            Text(row.name).truncationMode(.middle)
            Spacer()
            Text(row.process.value).monospacedDigit().layoutPriority(1)
        }
        .font(.callout)
        .lineLimit(1)
        .frame(height: Self.iconSize)
        .accessibilityElement(children: .combine)
    }
}
