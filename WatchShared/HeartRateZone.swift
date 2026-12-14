import Foundation

/// Where a reading sits against the hard-effort target. Compares the shown (whole) bpm.
enum HeartRateZone: Equatable, Sendable {
    case below, within, above

    init(_ bpm: Double, lower: Int, upper: Int) {
        let shown = Int(bpm.rounded())
        self = shown < lower ? .below : shown > upper ? .above : .within
    }

    var title: String {
        switch self {
        case .below: "Below range"
        case .within: "In range"
        case .above: "Above range"
        }
    }
}
