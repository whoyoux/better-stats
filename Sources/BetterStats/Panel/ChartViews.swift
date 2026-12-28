import BetterStatsCore
import SwiftUI

/// The recent past, with the newest value at the right edge. Drawn with `Canvas`, which needs less memory than Swift
/// Charts.
struct LineChart: View {
    let lines: [[Double]]
    let scale: Double

    var body: some View {
        Canvas { context, size in
            // The first line is the main one, so it goes on top.
            for (index, values) in lines.enumerated().reversed() {
                draw(values, isMain: index == 0, in: context, size: size)
            }
        }
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 6))
        .clipShape(.rect(cornerRadius: 6))
        .accessibilityHidden(true)
    }

    private func draw(_ values: [Double], isMain: Bool, in context: GraphicsContext, size: CGSize) {
        guard values.count > 1, scale > 0 else { return }
        let step = size.width / CGFloat(History.defaultCapacity - 1)
        // Keeps the whole width of the line visible at the bottom and the top.
        let inset: CGFloat = 1
        let points = values.enumerated().map { index, value in
            CGPoint(
                x: size.width - CGFloat(values.count - 1 - index) * step,
                y: size.height - inset - (size.height - 2 * inset) * min(max(value / scale, 0), 1)
            )
        }
        var line = Path()
        line.addLines(points)
        if isMain {
            var area = line
            area.addLine(to: CGPoint(x: points[points.count - 1].x, y: size.height))
            area.addLine(to: CGPoint(x: points[0].x, y: size.height))
            context.fill(area, with: .color(.accentColor.opacity(0.18)))
        }
        context.stroke(line, with: isMain ? .color(.accentColor) : .color(.secondary), style: .init(lineWidth: 1.5, lineJoin: .round))
    }
}

/// A bar filled from the left.
struct LevelBar: View {
    let level: Double?

    var body: some View {
        GeometryReader { geometry in
            Capsule().fill(.quaternary)
            if let level {
                Capsule().fill(Color.accentColor)
                    .frame(width: max(geometry.size.height, geometry.size.width * min(max(level, 0), 1)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// One small bar for each CPU core. All bars are equally wide, whatever the group sizes are.
struct CoresView: View {
    private static let gap: CGFloat = 2
    private static let groupGap: CGFloat = 12

    let groups: [PanelContent.CoreGroup]
    let width: CGFloat

    var body: some View {
        HStack(spacing: Self.groupGap) {
            ForEach(groups, id: \.name) { group in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: Self.gap) {
                        ForEach(Array(group.loads.enumerated()), id: \.offset) { bar($1) }
                    }
                    Text(group.name).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                }
                .fixedSize()
            }
        }
        .accessibilityHidden(true)
    }

    private var barWidth: CGFloat {
        let bars = CGFloat(groups.map(\.loads.count).reduce(0, +)), groups = CGFloat(groups.count)
        return max(1, (width - (groups - 1) * Self.groupGap - (bars - groups) * Self.gap) / bars)
    }

    private func bar(_ load: Double) -> some View {
        let height: CGFloat = 24
        return Rectangle().fill(.quaternary.opacity(0.5))
            .frame(width: barWidth, height: height)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.accentColor).frame(height: height * min(max(load, 0), 1))
            }
            .clipShape(.rect(cornerRadius: 2))
    }
}
