import Foundation

struct HealthFact {
    let title: String
    let body: String
    let source: String
    let url: URL
}

enum HealthFacts {
    static let aha = ResearchSources.aha
    static let who = ResearchSources.who
    static func fact(id: UUID, minutes: Double, age: Int) -> HealthFact {
        let facts: [(String, String, String, URL)] = [
            ("Short periods count", "WHO counts activity of any duration toward weekly totals.", "WHO · 2020 guidelines", who),
            ("Walking can be moderate activity", "AHA lists brisk walking as moderate activity. Judge effort, not speed alone.", "American Heart Association", aha),
            ("Spread activity through the week", "AHA: 150 moderate or 75 vigorous minutes weekly, or a mix. Spread them through the week.", "American Heart Association", aha),
            ("Use talking to judge effort", "Moderate: you can talk. Vigorous: talking is harder.", "American Heart Association", aha),
            ("Benefits beyond fitness", "Regular activity can support sleep, thinking, and quality of life.", "American Heart Association", aha),
            ("Activity is not limited to exercise", "Walking, housework, work, and leisure activity all count.", "WHO · 2020 guidelines", who),
            ("Increase gradually", "AHA recommends increasing activity gradually, especially when starting out.", "American Heart Association", aha),
            ("How activity minutes add up", "One vigorous minute counts as two moderate minutes. EleRun uses your reported effort.", "WHO · 2020 guidelines", who),
            ("Include strength activity", "WHO recommends strength work for major muscles at least twice weekly.", "WHO · 2020 guidelines", who),
            ("Some activity is better than none", "Start small. Build up gradually.", "WHO · 2020 guidelines", who),
            ("Spend less time sitting", "Replace sitting with movement, including light activity.", "WHO · 2020 guidelines", who),
            ("Balance matters as you get older", "For ages 65+, WHO recommends balance and strength activities three days weekly. These support daily function and help prevent falls.", "WHO · 2020 guidelines", who)
        ]
        let eligibleFacts = age >= 65 ? facts[...] : facts.dropLast()
        let index = id.uuidString.utf8.reduce(0) { $0 + Int($1) } % eligibleFacts.count
        let item = eligibleFacts[index]
        return HealthFact(title: item.0, body: item.1, source: item.2, url: item.3)
    }
}
