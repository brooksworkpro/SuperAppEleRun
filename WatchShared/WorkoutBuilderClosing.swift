import Foundation

/// The only steps EleRun takes with a live workout builder (iPhone or Apple Watch) when its
/// session ends. There is no step that saves: the builder's workout is always discarded, and
/// saving to Apple Health stays the person's export choice on iPhone.
enum WorkoutBuilderClosing {
    enum Step: Equatable, Sendable { case endCollection, discard }

    static func steps(collecting: Bool) -> [Step] {
        collecting ? [.endCollection, .discard] : [.discard]
    }

    static func close(_ builder: some DiscardOnlyWorkoutBuilder, collecting: Bool, at date: Date) async {
        for step in steps(collecting: collecting) {
            switch step {
            case .endCollection:
                do { try await builder.endCollection(at: date) }
                catch { NSLog("EleRun live heart rate collection did not end cleanly.") }
            case .discard:
                builder.discardWorkout()
            }
        }
    }
}

/// What EleRun may do with a live workout builder at the end. It has no finish call, so the
/// builder's workout can't be saved.
protocol DiscardOnlyWorkoutBuilder: Sendable {
    func endCollection(at endDate: Date) async throws
    func discardWorkout()
}
