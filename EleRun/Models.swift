import Foundation

enum ReferenceSex: String, Codable, CaseIterable, Identifiable {
    case female = "Female", male = "Male"
    var id: String { rawValue }
}

enum Appearance: String, Codable, CaseIterable, Identifiable {
    case system = "System", light = "Light", dark = "Dark"
    var id: String { rawValue }
}

struct RunnerProfile: Codable, Equatable {
    var name: String
    var age: Int
    var referenceSex: ReferenceSex
    var heightCM: Double
    var weightKG: Double
    var waistInches: Double
    var restingHR: Int
    var homeElevationM: Double
    var runDays: [Int]?
    var sessionMinutes: Int?
    var systolic: Int?
    var diastolic: Int?
    var exerciseHabits: ExerciseHabits?
    /// Age entered on this date; optional for journals saved before age tracking.
    var ageSetAt: Date?

    func currentAge(at date: Date = .now) -> Int {
        guard let ageSetAt else { return age }
        return age + Self.completedYears(since: ageSetAt, at: date)
    }

    static func completedYears(since start: Date, at date: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let firstDay = calendar.startOfDay(for: start)
        let today = calendar.startOfDay(for: date)
        guard today >= firstDay else { return 0 }
        let years = calendar.component(.year, from: today) - calendar.component(.year, from: firstDay)
        let anniversary = calendar.date(byAdding: .year, value: years, to: firstDay) ?? today
        return max(0, years - (today < anniversary ? 1 : 0))
    }

    var hasBasicInfo: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && heightCM.isFinite && (100...230).contains(heightCM)
            && weightKG.isFinite && (30...350).contains(weightKG)
            && waistInches.isFinite && (18...80).contains(waistInches)
            && (35...130).contains(restingHR)
    }

    static let sample = RunnerProfile(name: "", age: 42, referenceSex: .female,
        heightCM: 170, weightKG: 70, waistInches: 32.5, restingHR: 62, homeElevationM: 120)
    static let fresh = RunnerProfile(name: "", age: 35, referenceSex: .female,
        heightCM: 170, weightKG: 70, waistInches: 32, restingHR: 65, homeElevationM: 0)
}

enum Effort: String, Codable, CaseIterable, Identifiable {
    case light = "Light", moderate = "Moderate", vigorous = "Vigorous"
    var id: String { rawValue }
    var multiplier: Double {
        switch self { case .light: 0; case .moderate: 1; case .vigorous: 2 }
    }
    var guidance: String {
        switch self {
        case .light: "Easy breathing. You could sing."
        case .moderate: "You can talk, but not sing."
        case .vigorous: "Only a few words before a breath."
        }
    }
}

struct WorkoutRecord: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var title: String
    var seconds: Double
    var distanceKM: Double?
    var effort: Effort
    var note: String = ""
    var capture: WorkoutCapture?
    var training: TrainingFeedback?
    var endedAt: Date?
    var distanceWasEdited: Bool?
    // Reviewed/manual distance is authoritative. Older GPS records may only have
    // capture meters; never replace an explicitly cleared distance with that capture.
    var completedDistanceKM: Double? {
        if let distanceKM {
            return distanceKM.isFinite && distanceKM >= 0 ? distanceKM : nil
        }
        guard distanceWasEdited != true else { return nil }
        return capture?.recordedDistanceKM
    }
    // Keep recorded clock times separate from active duration, which excludes pauses.
    var completedEndDate: Date? {
        if let capturedStart = capture?.startedAt, capturedStart != date { return nil }
        guard let end = endedAt ?? capture?.finishedAt,
              end >= date, end.timeIntervalSince(date).isFinite else { return nil }
        return end
    }
    var completedTotalSeconds: Double {
        completedEndDate?.timeIntervalSince(date) ?? seconds
    }
    var heartMinutes: Double { seconds / 60 * effort.multiplier }
    func pace(units: RunUnits) -> String {
        units.pace(seconds: seconds, kilometers: completedDistanceKM ?? 0)
    }
    static func clock(_ value: Double) -> String {
        let seconds = max(0, Int(value))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}

struct FitnessResult: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var vo2max: Double
    var source: String
    var fieldTest: FieldTestPerformance?

    var isReliable: Bool {
        guard date <= .now, vo2max.isFinite, vo2max > 0 else { return false }
        guard let fieldTest else { return true }
        guard let estimate = fieldTest.estimate else { return false }
        return abs(estimate - vo2max) < 0.0001 && source == fieldTest.sourceKey
    }
}

struct WeeklyCheckIn: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var energy: Int
    var recovery: String
    var restingHR: Int
    var warningSymptoms: Bool
    var note: String
    var overall: Int?
    var sleep: Int?
    var mood: Int?
    var weightKG: Double?
    var waistInches: Double?
    var systolic: Int?
    var diastolic: Int?
    var chestPain: Bool?
    var dizziness: Bool?
    var movementPain: Bool?
}

enum WorkoutKind: String, Codable, CaseIterable, Identifiable {
    case walkRun = "Walk & jog", walk = "Easy walk"
    var id: String { rawValue }
    var phases: [WorkoutPhase] { phases(minutes: 20) }
    func phases(minutes: Int) -> [WorkoutPhase] {
        let mainSeconds = Double(max(1, minutes - 8) * 60)
        var result = [WorkoutPhase(id: 0, title: "Warm up", seconds: 240, cue: "Walk gently. Let your breathing find its rhythm.")]
        if self == .walkRun {
            let rounds = 6
            for round in 0..<rounds {
                result.append(WorkoutPhase(id: 1 + round * 2, title: "Easy jog", seconds: mainSeconds / 12,
                    cue: "Keep it conversational. Short steps, relaxed shoulders."))
                result.append(WorkoutPhase(id: 2 + round * 2, title: "Walk", seconds: mainSeconds / 12,
                    cue: "Recover at your own pace. Walking is part of the plan."))
            }
        } else {
            result.append(WorkoutPhase(id: 1, title: "Easy walk", seconds: mainSeconds,
                cue: "Choose a comfortable pace. You should still be able to talk."))
        }
        result.append(WorkoutPhase(id: 20, title: "Cool down", seconds: 240,
            cue: "Slow your steps gradually and let your breathing settle."))
        return result
    }
    var totalSeconds: Double { phases.reduce(0) { $0 + $1.seconds } }
}

struct WorkoutPhase: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let title: String
    let seconds: Double
    let cue: String
    /// Optional so plans saved before phase kinds existed still decode.
    var kind: PhaseKind? = nil
    /// Hard interval efforts (jogging, or brisk or uphill walking). Missing means easy.
    var intensity: PhaseIntensity? = nil
    var isHard: Bool { intensity == .hard }
}

enum PhaseIntensity: String, Codable, Sendable {
    case hard
}

enum PhaseKind: String, Codable, Sendable {
    case warmUp, walk, jog, coolDown
}

extension WorkoutPhase {
    /// Plan logic reads the kind, never the display title. Plans saved before
    /// kinds existed fall back to their original English titles.
    var resolvedKind: PhaseKind {
        if let kind { return kind }
        switch title {
        case "Warm up": return .warmUp
        case "Cool down": return .coolDown
        case "Easy jog", "Hard effort": return .jog
        default: return .walk
        }
    }
}

struct ActiveSession: Codable, Identifiable, Equatable {
    var id = UUID()
    var startedAt: Date
    var kind: WorkoutKind
    var accumulated: Double = 0
    var resumedAt: Date?
    var goalMinutes: Int?
    var plan: TrainingPlan?
    var options: WorkoutOptions?
    var capture: WorkoutCapture?
    var checkpoint: Date?
    var autoPaused: Bool?
    var recovered: Bool?
    var totalSeconds: Double { phases.reduce(0) { $0 + $1.seconds } }
    var phases: [WorkoutPhase] {
        if let plan, !plan.phases.isEmpty { return plan.phases }
        return kind.phases(minutes: goalMinutes ?? 20)
    }
    var isPaused: Bool { resumedAt == nil }
    func elapsed(at now: Date) -> Double {
        let extra = resumedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0
        return min(totalSeconds, accumulated + extra)
    }
    func phase(at now: Date) -> (WorkoutPhase, Double) {
        var remaining = elapsed(at: now)
        for phase in phases {
            if remaining < phase.seconds { return (phase, remaining) }
            remaining -= phase.seconds
        }
        return (phases.last!, phases.last!.seconds)
    }
}

struct SavedState: Codable, Equatable {
    var schemaVersion = 1
    var profile: RunnerProfile
    var workouts: [WorkoutRecord] = []
    var fitnessResults: [FitnessResult] = []
    var checkIns: [WeeklyCheckIn] = []
    var activeSession: ActiveSession?
    var appearance: Appearance = .dark
    var preferences: RunnerPreferences?
    var runnerVault: RunnerVault?
    var healthSnapshot: HealthSnapshot?
    var fitnessJourney: FitnessJourney?
    var isDemo = false
}

// An EleRun comparison, not a clinically validated biological-age calculation.
// Loe et al. 2013, Table 2. Interpolate sex-specific VO2max means at decade midpoints.
enum FitnessScience {
    static func cardioAge(vo2max: Double, sex: ReferenceSex) -> Double {
        let means: [Double] = sex == .female
            ? [43.0, 40.0, 38.4, 34.4, 31.1, 28.3]
            : [54.4, 49.1, 47.2, 42.6, 39.2, 35.3]
        if vo2max >= means[0] { return 25 }
        if vo2max <= means[5] { return 75 }
        for index in 0..<5 where vo2max <= means[index] && vo2max >= means[index + 1] {
            let fraction = (means[index] - vo2max) / (means[index] - means[index + 1])
            return 25 + Double(index) * 10 + fraction * 10
        }
        return 75
    }
    static func ageLabel(_ age: Double) -> String {
        if age <= 25 { return "≤25" }
        if age >= 75 { return "75+" }
        return "\(Int(age.rounded()))"
    }
}
