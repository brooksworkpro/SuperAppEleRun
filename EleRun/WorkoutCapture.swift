import Foundation
import CoreLocation

enum RecordingMode: String, Codable, CaseIterable, Identifiable {
    case outdoor = "Outdoor GPS", indoor = "Indoor / treadmill"
    var id: String { rawValue }
}

struct WorkoutOptions: Codable, Equatable {
    var mode: RecordingMode = .outdoor
    var voice = true
    var autoPause = true
    // Keep the saved encouragement key and its default; Chatty is its UI name.
    var encouragement = true
    var chatty: Bool {
        get { encouragement }
        set { encouragement = newValue }
    }
    // Retain the old system-voice key for saved journal compatibility only.
    var voiceIdentifier: String?
    var voiceVolume: Double = 1
    var coachVoice: CoachVoice?
    var focus: CoachFocus = .adaptive
    var selectedCoach: CoachVoice { coachVoice ?? .sarah }
}

extension WorkoutOptions {
    enum CodingKeys: String, CodingKey {
        case mode, voice, autoPause, encouragement, voiceIdentifier, voiceVolume, coachVoice, focus
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        mode = try values.decodeIfPresent(RecordingMode.self, forKey: .mode) ?? .outdoor
        voice = try values.decodeIfPresent(Bool.self, forKey: .voice) ?? true
        autoPause = try values.decodeIfPresent(Bool.self, forKey: .autoPause) ?? true
        encouragement = try values.decodeIfPresent(Bool.self, forKey: .encouragement) ?? true
        voiceIdentifier = try values.decodeIfPresent(String.self, forKey: .voiceIdentifier)
        voiceVolume = try values.decodeIfPresent(Double.self, forKey: .voiceVolume) ?? 1
        let savedCoach = try values.decodeIfPresent(String.self, forKey: .coachVoice)
        coachVoice = savedCoach.flatMap(CoachVoice.init(rawValue:))
        let savedFocus = try values.decodeIfPresent(String.self, forKey: .focus)
        focus = savedFocus.flatMap(CoachFocus.init(rawValue:)) ?? .adaptive
    }
}

struct RoutePoint: Codable, Equatable, Identifiable, Sendable {
    // Location fixes have distinct timestamps. Legacy UUID keys are ignored by Codable.
    var id: Date { date }
    var latitude: Double
    var longitude: Double
    var altitude: Double?
    var accuracy: Double
    var date: Date
    var elapsed: Double
    var speed: Double?
    var segment: Int
    var phase: String
    var cumulativeDistanceMeters: Double?
    var verticalAccuracy: Double?
    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    var location: CLLocation {
        CLLocation(coordinate: coordinate, altitude: altitude ?? 0, horizontalAccuracy: accuracy,
                   verticalAccuracy: altitude == nil ? -1 : (verticalAccuracy ?? 10), timestamp: date)
    }
}

struct WorkoutSplit: Codable, Equatable, Identifiable {
    var id: Int
    var seconds: Double
}

struct WorkoutCapture: Codable, Equatable {
    var mode: RecordingMode
    var startedAt: Date?
    var finishedAt: Date?
    var recordedSeconds: Double?
    var points: [RoutePoint] = []
    var distanceMeters: Double = 0
    var ascentMeters: Double = 0
    var elevationTotals: RecordedElevation?
    var splits: [WorkoutSplit] = []
    var gaps: Int = 0
    var heartRate: [HeartReading] = []
    // Optional for journals and backups created before post-run Health checks.
    var heartRateSource: String?
    /// True when the iOS 26+ workout session sent live heart rate; missing in older captures.
    var liveHeartRate: Bool?
    var pauses: [WorkoutPause] = []
    /// A saved workout's link to its workout file and the summaries read instead of it. While
    /// set, `points` and `heartRate` stay empty in the journal; `EleRunStore.fullCapture(of:)`
    /// fills them from the file for screens that draw the route or export it.
    var series: WorkoutSeriesInfo?
    /// Points or readings held here rather than in a workout file.
    var hasInlineSeries: Bool { !points.isEmpty || !heartRate.isEmpty }
    var routePointCount: Int { series?.points ?? points.count }
    var recordedDistanceKM: Double? {
        guard mode == .outdoor, distanceMeters.isFinite, distanceMeters > 0 else { return nil }
        return distanceMeters / 1000
    }
    var averageHR: Double? {
        guard !heartRate.isEmpty else { return nil }
        return heartRate.reduce(0) { $0 + $1.bpm } / Double(heartRate.count)
    }
}

struct WorkoutPause: Codable, Equatable {
    var start: Date
    var end: Date?
}

struct HeartReading: Codable, Equatable {
    var date: Date
    var bpm: Double
}

struct TrainingFeedback: Codable, Equatable {
    var stage: Int
    var plannedSeconds: Double
    var feeling: WorkoutFeeling?
    // Optional: legacy workouts remain readable without inventing their jog exposure.
    var plan: TrainingPlan?
}

enum WorkoutFeeling: Int, Codable, CaseIterable, Identifiable {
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

struct TrainingPlan: Codable, Equatable {
    var stage: Int
    var title: String
    var reason: String
    var phases: [WorkoutPhase]
    var configuration: TrainingConfiguration?
    var adjustment: TrainingAdjustment?
    /// Which progression rules planned this session: 2 = jogging steps after every two finished
    /// sessions (December 2026). Missing in earlier plans, which never count toward a step.
    var progressionRules: Int?
    /// The cardio-age phase that planned this session (Build, Raise or Keep). Missing in
    /// plans saved before phases existed.
    var cardioPhase: CardioPhase?
    var totalSeconds: Double { phases.reduce(0) { $0 + $1.seconds } }
    var minutes: Int { Int((totalSeconds / 60).rounded()) }
    var mainSeconds: Double { phases.dropFirst().dropLast().reduce(0) { $0 + $1.seconds } }
    var jogSeconds: Double { phases.filter { $0.resolvedKind == .jog }.reduce(0) { $0 + $1.seconds } }
    /// An interval session: hard efforts with easy recoveries between them.
    var isInterval: Bool { phases.contains(where: \.isHard) }
}
