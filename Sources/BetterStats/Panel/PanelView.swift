import BetterStatsCore
import SwiftUI

/// What the open panel shows. Changing it updates the panel.
@Observable final class PanelModel {
    var content: PanelContent
    /// Nil until the first list is ready.
    var processes: [ProcessRow]?
    let processMetric: ProcessMetric?
    /// The process under the pointer.
    var hoveredProcess: pid_t?
    var quitStep = QuitStep.list

    init(content: PanelContent, processMetric: ProcessMetric?) {
        self.content = content
        self.processMetric = processMetric
    }
}

struct PanelView: View {
    static let width: CGFloat = 260
    private static let padding: CGFloat = 14

    let model: PanelModel
    let openActivityMonitor: () -> Void
    let openSettings: () -> Void
    let quit: (ProcessIdentity, ProcessQuitter.Method) throws(ProcessQuitter.Failure) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            chart
            if !model.content.cores.isEmpty { 
                CoresView(groups: model.content.cores, width: Self.width - 2 * Self.padding)
            }
            if !model.content.rows.isEmpty { rows }
            if let metric = model.processMetric { ProcessListView(model: model, metric: metric, quit: quit) }
            footer
        }
        .padding(Self.padding)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        HStack {
            Text(model.content.title).font(.headline)
            Spacer()
            switch model.content.value {
            case .value(let value):
                Text(value).font(.system(size: 26, weight: .medium)).monospacedDigit()
                    .foregroundStyle(model.content.attention.color.map { Color(nsColor: $0) } ?? .primary)
            case .rates(let down, let up):
                VStack(alignment: .trailing, spacing: 0) {
                    rate(down, arrow: "arrow.down", color: .accentColor)
                    rate(up, arrow: "arrow.up", color: .secondary)
                }
            }
        }
        // The same height with one large line and with two small ones.
        .frame(height: 32)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.content.value.spoken(title: model.content.title, attention: model.content.attention))
        .accessibilityAddTraits(.isHeader)
    }

    /// The arrow has the colour of the line in the chart, so no separate legend is needed.
    private func rate(_ value: String, arrow: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: arrow).font(.system(size: 9, weight: .bold)).foregroundStyle(color)
            Text(value).font(.system(size: 13, weight: .medium)).monospacedDigit()
        }
    }

    @ViewBuilder private var chart: some View {
        switch model.content.chart {
        case .lines(let lines, let scale): LineChart(lines: lines, scale: scale).frame(height: 48)
        case .level(let level): LevelBar(level: level).frame(height: 8)
        }
    }

    private var rows: some View {
        VStack(spacing: 5) {
            ForEach(model.content.rows, id: \.label) { row in
                HStack {
                    Text(row.label).foregroundStyle(.secondary)
                    Spacer()
                    Text(row.value).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
        }
        .font(.callout)
        .lineLimit(1)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            HStack {
                Button("Activity Monitor", action: openActivityMonitor)
                Spacer()
                Button("Settings", systemImage: "gearshape", action: openSettings).labelStyle(.iconOnly).help("Settings")
            }
            .buttonStyle(.plain)
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }
}
