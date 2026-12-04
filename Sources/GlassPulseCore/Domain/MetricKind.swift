import Foundation

/// One of the four monitored hardware domains displayed on a GlassPulse Card.
public enum MetricKind: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case cpu
    case memory
    case gpu
    case power

    public var id: String { rawValue }

    /// Full human-readable display title matching GlassPulse domain terminology.
    public var title: String {
        switch self {
        case .cpu:
            "CPU"
        case .memory:
            "Memory"
        case .gpu:
            "GPU"
        case .power:
            "Power & Temps"
        }
    }

    /// Compact label suitable for the Menu Bar summary.
    public var shortTitle: String {
        switch self {
        case .cpu:
            "CPU"
        case .memory:
            "Mem"
        case .gpu:
            "GPU"
        case .power:
            "Pwr"
        }
    }
}
