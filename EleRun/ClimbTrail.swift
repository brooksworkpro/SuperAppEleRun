import CoreGraphics
import Foundation

/// The sky's time of day, from the phone's clock only.
enum ClimbTime: String, CaseIterable, Sendable {
    case morning = "Morning", day = "Day", evening = "Evening", night = "Night"

    /// The hour each one starts. Night runs through midnight.
    private static let starts: [(hour: Int, time: ClimbTime)] = [(5, .morning), (11, .day), (17, .evening), (21, .night)]

    static func at(_ date: Date = .now, calendar: Calendar = .current) -> ClimbTime {
        let hour = calendar.component(.hour, from: date)
        return starts.last { $0.hour <= hour }?.time ?? .night
    }

    /// When the sky changes next.
    static func nextChange(after date: Date = .now, calendar: Calendar = .current) -> Date {
        starts.compactMap {
            calendar.nextDate(after: date, matching: DateComponents(hour: $0.hour, minute: 0, second: 0), matchingPolicy: .nextTime)
        }.min() ?? date.addingTimeInterval(3600)
    }
}

/// The trail's points and the scene's numbers, in the 402 × 874 space the pictures use.
/// `lead` runs under the panel; `trail` runs from the panel to the summit.
struct ClimbTrail: Decodable, Sendable {
    struct Pass: Decodable, Sendable { let width, blur, opacity: Double }
    struct Bloom: Decodable, Sendable { let blur, opacity: Double }
    struct Width: Decodable, Sendable { let max, min, from, over, floor: Double }
    /// How strong the white parts and the part still to come are, next to a lit part.
    struct Strength: Decodable, Sendable { let unlit, ahead, upcoming: Double }
    struct Tone: Decodable, Sendable {
        let colors: [String]
        let stops: [Double]
        let glow: String
        let glowOpacity: Double
    }
    struct Number: Decodable, Sendable {
        let centerX, top, bottom, glowRadius: Double
        let morning, day, evening, night: Tone
        func tone(_ time: ClimbTime) -> Tone {
            switch time {
            case .morning: morning
            case .day: day
            case .evening: evening
            case .night: night
            }
        }
    }

    let space: [Double]
    let summit: CGPoint
    /// The session's share of the trail; the rest is the way still ahead.
    let litShare: Double
    let doneDotPoint: Int
    let width: Width
    let passes: [Pass]
    let bloom: Bloom
    let strength: Strength
    let number: Number
    let lead: [CGPoint]
    let trail: [CGPoint]

    /// In the app bundle, checked by `ClimbTests`.
    static let shared: ClimbTrail = {
        guard let url = Bundle.main.url(forResource: "climb-trail", withExtension: "json"),
              let trail = try? JSONDecoder().decode(ClimbTrail.self, from: Data(contentsOf: url)) else {
            preconditionFailure("climb-trail.json is missing from the app.")
        }
        return trail
    }()

    /// The light's width at a height on the screen: wide by the panel, thin by the summit.
    func lightWidth(at y: Double) -> Double {
        max(width.min, width.max * min(1, max(width.floor, (y / space[1] - width.from) / width.over)))
    }

    /// The place on the trail at 0 (the panel) to 1 (the summit).
    func point(at fraction: Double) -> CGPoint {
        let place = min(1, max(0, fraction)) * Double(trail.count - 1)
        let first = trail[Int(place)], second = trail[min(trail.count - 1, Int(place) + 1)]
        let rest = place - place.rounded(.down)
        return CGPoint(x: first.x + (second.x - first.x) * rest, y: first.y + (second.y - first.y) * rest)
    }
}

/// One stretch of the trail in one color. The strength darkens the color; it's never transparency.
struct ClimbStretch: Hashable, Sendable {
    enum Tint: Hashable, Sendable { case white, warmUp, walk, jog }
    var from = 0.0
    var to = 1.0
    var tint: Tint
    var strength: Double
}

/// How the trail is lit for what Today shows.
struct ClimbLighting: Hashable, Sendable {
    /// From the panel to the summit, in order.
    var stretches: [ClimbStretch]
    var lead: ClimbStretch
    /// Where the white dot stands, when there is one.
    var marker: Double?

    /// The glass panel can hide the first few switchbacks on shorter phones.
    /// Fit the same phase proportions *above* its rim, leaving the summit ahead.
    /// All positions are expressed in the artwork's normalized trail coordinates.
    func visible(above panelY: Double, trail: ClimbTrail = .shared) -> Self {
        guard panelY.isFinite, !stretches.isEmpty, lead.tint != .white, start == 0,
              let lastHidden = trail.trail.lastIndex(where: { $0.y > panelY - 14 }) else { return self }
        let first = min(lastHidden + 1, trail.trail.count - 2)
        let offset = Double(first) / Double(trail.trail.count - 1)
        func place(_ phase: Double) -> Double { offset + (1 - offset) * phase }
        var fitted = self
        fitted.stretches = stretches.map {
            ClimbStretch(from: place($0.from), to: place($0.to), tint: $0.tint, strength: $0.strength)
        }
        fitted.marker = marker.map(place)
        return fitted
    }

    var start: Double { stretches.first?.from ?? 0 }
    var finish: Double { stretches.last { $0.tint != .white }?.to ?? 0 }

    /// The active-time clock is separate from the expensive lighting. Pauses
    /// freeze the marker and resuming preserves the time already earned.
    static func runningInterval(_ session: ActiveSession) -> DateInterval? {
        let duration = session.totalSeconds
        guard let resumed = session.resumedAt, duration.isFinite, duration > 0,
              session.accumulated.isFinite, session.accumulated < duration else { return nil }
        return DateInterval(start: resumed.addingTimeInterval(-max(0, session.accumulated)), duration: duration)
    }

    func position(at date: Date, in interval: DateInterval) -> Double {
        let progress = date.timeIntervalSince(interval.start) / max(1, interval.duration)
        return start + (finish - start) * min(1, max(0, progress))
    }

    /// Rest day, paused, check due, safety hold, and every screen but Today.
    static let unlit = plain(ClimbTrail.shared.strength.unlit)
    /// A finished workout before its light fills in.
    static let unfilled = plain(ClimbTrail.shared.strength.ahead)
    static let done: ClimbLighting = {
        let trail = ClimbTrail.shared
        return ClimbLighting(stretches: [ClimbStretch(to: trail.litShare, tint: .jog, strength: 1), ahead],
                             lead: ClimbStretch(tint: .jog, strength: 1),
                             marker: Double(trail.doneDotPoint) / Double(trail.trail.count - 1))
    }()

    /// The session's phases in order, each as long as its share of the time.
    static func planned(_ phases: [WorkoutPhase]) -> ClimbLighting { session(phases, progress: nil) }
    /// The part already done at full strength, the rest dimmer, and the dot between them.
    static func inProgress(_ phases: [WorkoutPhase], progress: Double) -> ClimbLighting {
        session(phases, progress: progress.isFinite ? min(1, max(0, progress)) : 0)
    }

    private static var ahead: ClimbStretch {
        ClimbStretch(from: ClimbTrail.shared.litShare, tint: .white, strength: ClimbTrail.shared.strength.ahead)
    }
    private static func plain(_ strength: Double) -> ClimbLighting {
        let white = ClimbStretch(tint: .white, strength: strength)
        return ClimbLighting(stretches: [white], lead: white, marker: nil)
    }

    private static func session(_ phases: [WorkoutPhase], progress: Double?) -> ClimbLighting {
        let lit = ClimbTrail.shared.litShare, upcoming = ClimbTrail.shared.strength.upcoming
        let phases = phases.filter { $0.seconds.isFinite && $0.seconds > 0 }
        let total = phases.reduce(0) { $0 + $1.seconds }
        guard total > 0, let first = phases.first else { return unlit }
        let now = progress.map { $0 * lit }
        // The easy parts of an interval session are dimmer, as in IntervalBar.
        let intervals = phases.contains(where: \.isHard)
        var stretches: [ClimbStretch] = [], elapsed = 0.0
        for phase in phases {
            let from = elapsed / total * lit
            elapsed += phase.seconds
            let to = elapsed / total * lit
            let tint = tint(phase.resolvedKind)
            let strength = intervals && !phase.isHard && (tint == .jog || tint == .walk) ? IntervalBar.easyOpacity : 1
            guard let now else {
                stretches.append(ClimbStretch(from: from, to: to, tint: tint, strength: strength))
                continue
            }
            if from < now { stretches.append(ClimbStretch(from: from, to: min(to, now), tint: tint, strength: strength)) }
            if to > now { stretches.append(ClimbStretch(from: max(from, now), to: to, tint: tint, strength: strength * upcoming)) }
        }
        return ClimbLighting(stretches: stretches + [ahead],
                             lead: ClimbStretch(tint: tint(first.resolvedKind), strength: 1), marker: now)
    }

    private static func tint(_ kind: PhaseKind) -> ClimbStretch.Tint {
        switch kind {
        case .warmUp, .coolDown: .warmUp
        case .walk: .walk
        case .jog: .jog
        }
    }
}
