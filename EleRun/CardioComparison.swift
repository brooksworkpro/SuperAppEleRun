import Foundation

/// How a cardio age compares with the person's age, in the words every screen uses.
struct CardioComparison: Equatable {
    /// Whole years, as shown. Above their age is positive.
    let difference: Int

    init(cardioAge: Double, realAge: Int) { difference = Int(cardioAge.rounded()) - realAge }

    var text: String {
        if difference == 0 { return "Right at your age" }
        let years = "\(abs(difference)) \(abs(difference) == 1 ? "year" : "years")"
        return difference > 0 ? "\(years) above your age" : "\(years) younger than your age"
    }
}

extension EleRunStore {
    /// Nil without a cardio age.
    var cardioComparison: CardioComparison? {
        cardioAge.flatMap { $0.isFinite ? CardioComparison(cardioAge: $0, realAge: profile.age) : nil }
    }
}
