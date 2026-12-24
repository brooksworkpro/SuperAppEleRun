import Foundation

/// How a cardio age compares with the person's age, in the words every screen uses.
struct CardioComparison: Equatable {
    /// Whole years, as shown. Above their age is positive.
    let difference: Int

    /// “≤25” and “75+” cover every age beyond them, so someone of 22 at ≤25, or of 80 at 75+, is
    /// right at their age: the scale can't say how far they are from it.
    init(cardioAge: Double, realAge: Int) {
        let covered = cardioAge <= 25 && realAge < 25 || cardioAge >= 75 && realAge > 75
        difference = covered ? 0 : Int(cardioAge.rounded()) - realAge
    }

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
