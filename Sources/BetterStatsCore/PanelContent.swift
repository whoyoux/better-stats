/// Everything a panel shows apart from its list of processes. It holds finished text, so it can be tested and drawn
/// without any hardware.
public struct PanelContent: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        public let label: String
        public let value: String

        public init(_ label: String, _ value: String) {
            self.label = label
            self.value = value
        }
    }

    public enum Chart: Equatable, Sendable {
        /// One or two lines, each with its oldest value first. `scale` is the value at the top edge.
        case lines([[Double]], scale: Double)
        /// How full something is, from 0 to 1. For values that hardly change while someone is looking.
        case level(Double?)
    }

    public struct CoreGroup: Equatable, Sendable {
        /// For example "Performance".
        public let name: String
        /// From 0 to 1, one for each core.
        public let loads: [Double]
    }

    public var title: String
    public var value: ItemText
    /// Sets the colour of the value.
    public var attention = Attention.normal
    public let chart: Chart
    public var cores: [CoreGroup] = []
    public var rows: [Row] = []
}
