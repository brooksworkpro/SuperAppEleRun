/// How a planned session felt, asked when it finishes on iPhone or Apple Watch.
enum WorkoutFeeling: Int, Codable, CaseIterable, Identifiable, Sendable {
    case easy = 1, comfortable, justRight, hard, tooMuch
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .easy: "Easy"
        case .comfortable: "Comfortable"
        case .justRight: "Just right"
        case .hard: "Hard"
        case .tooMuch: "Too much"
        }
    }
}
