import Foundation
import CoreLocation
import Observation

@MainActor @Observable
final class WorkoutRuntime {
    let gps = WorkoutGPS()
    var distanceMeters: Double = 0
    var currentSpeed: Double?
    var currentHR: HeartReading?
    var status: String?
    var activityMessage: String? { activity.message }
    var capture: WorkoutCapture? { recorder?.capture }
    @ObservationIgnored private weak var journal: EleRunStore?
    @ObservationIgnored private var recorder: RouteRecorder?
    @ObservationIgnored private var sessionID: UUID?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let coach = VoiceCoach()
    @ObservationIgnored private let activity = WorkoutActivityController()
    @ObservationIgnored private var backgroundSession: Any?
    @ObservationIgnored private var lastPhase: Int?
    @ObservationIgnored private var lastCheckpoint = Date.distantPast
    @ObservationIgnored private var lastEncouragement: Double = 0
    @ObservationIgnored private var lastHeartQuery = Date.distantPast
    @ObservationIgnored private var warned: Set<Int> = []
    @ObservationIgnored private var halfway: Set<Int> = []
    @ObservationIgnored private var ended = false
    @ObservationIgnored private var stationarySince: Date?
    @ObservationIgnored private var movingSince: Date?
    @ObservationIgnored private var manualGraceUntil: Date = .distantPast

    init(journal: EleRunStore) {
        self.journal = journal
        gps.onLocation = { [weak self] in self?.received($0) }
        gps.onGap = { [weak self] in
            self?.recorder?.gap()
            self?.stationarySince = nil
            self?.movingSince = nil
        }
        coach.onInterruption = { [weak self] in
            self?.status = "Audio interrupted · workout paused. Resume when you are ready."
            self?.journal?.pauseSession()
        }
        coach.onRouteLoss = { [weak self] in
            self?.status = "Headphones disconnected · workout paused. Check your audio, then resume."
            self?.journal?.pauseSession()
        }
    }

    func attach(to session: ActiveSession) {
        guard sessionID != session.id else { return }
        stop()
        sessionID = session.id
        recorder = RouteRecorder(capture: session.capture ?? WorkoutCapture(mode: session.options?.mode ?? .indoor))
        distanceMeters = recorder?.capture.distanceMeters ?? 0
        coach.begin(session.options ?? WorkoutOptions(mode: .indoor, voice: false, autoPause: false))
        lastPhase = nil
        lastEncouragement = session.elapsed(at: .now)
        ended = false
        warned.removeAll()
        halfway.removeAll()
        status = session.recovered == true ? "Session restored and paused at its last checkpoint. Resume to continue recording." : nil
        if !session.isPaused { startSensors(session) }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.tick()
                do { try await Task.sleep(for: .seconds(1)) } catch { break }
            }
        }
    }

    private func startSensors(_ session: ActiveSession) {
        if session.options?.mode == .outdoor { gps.start(autoPause: session.options?.autoPause == true) }
        if #available(iOS 26, *), let journal {
            let background = (backgroundSession as? BackgroundWorkoutSession) ?? BackgroundWorkoutSession()
            background.onFailure = { [weak self] in self?.status = "Background workout access was interrupted. Outdoor GPS continues; keep EleRun open for indoor voice cues." }
            background.start(health: journal.health.store, mode: session.options?.mode ?? .indoor, walking: session.kind == .walk)
            backgroundSession = background
        }
    }

    func pauseChanged(_ session: ActiveSession, manual: Bool) {
        guard session.id == sessionID else { attach(to: session); return }
        recorder?.gap()
        stationarySince = nil
        movingSince = nil
        if session.isPaused {
            if recorder?.capture.pauses.last?.end != nil || recorder?.capture.pauses.isEmpty == true {
                recorder?.capture.pauses.append(.init(start: .now))
            }
            if session.autoPaused != true { gps.stop() }
            coach.speak(session.autoPaused == true ? "You appear to have stopped. Auto-paused. Resume manually if you are still moving." : "Workout paused. Take your time.", priority: true)
        } else {
            if let last = recorder?.capture.pauses.indices.last, recorder?.capture.pauses[last].end == nil {
                recorder?.capture.pauses[last].end = .now
            }
            if manual { manualGraceUntil = .now.addingTimeInterval(25); coach.resumePermission(); status = nil }
            startSensors(session)
            coach.speak("Resuming your workout. Ease back in at a comfortable pace.", priority: true)
        }
        if #available(iOS 26, *), let background = backgroundSession as? BackgroundWorkoutSession { background.setPaused(session.isPaused) }
        persist(force: true)
        Task { await updateActivity(force: true) }
    }

    private func received(_ location: CLLocation) {
        guard let journal, let session = journal.state.activeSession, session.id == sessionID else { return }
        detectStop(location, session: session)
        guard let updated = journal.state.activeSession, !updated.isPaused,
              updated.elapsed(at: .now) < updated.totalSeconds else { return }
        recorder?.accept(location, elapsed: updated.elapsed(at: location.timestamp), phase: updated.phase(at: location.timestamp).0.title)
        distanceMeters = recorder?.capture.distanceMeters ?? 0
        currentSpeed = recorder?.speed
        persist(force: false)
    }

    private func detectStop(_ location: CLLocation, session: ActiveSession) {
        guard session.options?.autoPause == true, gps.motionAllowed, Date.now >= manualGraceUntil,
              let motionDate = gps.motionDate, Date.now.timeIntervalSince(motionDate) < 90,
              location.horizontalAccuracy <= 20, location.speedAccuracy >= 0, location.speedAccuracy <= 0.7,
              location.speed >= 0, session.elapsed(at: .now) >= 20 else {
            stationarySince = nil
            movingSince = nil
            return
        }
        let now = Date.now
        if !session.isPaused {
            if gps.stationary && !gps.moving && location.speed < 0.25 {
                stationarySince = stationarySince ?? now
                if now.timeIntervalSince(stationarySince!) >= 12 { journal?.setSessionPaused(true, automatic: true) }
            } else { stationarySince = nil }
        } else if session.autoPaused == true {
            if gps.moving || location.speed >= 0.5 {
                movingSince = movingSince ?? now
                if now.timeIntervalSince(movingSince!) >= 3 { journal?.setSessionPaused(false, automatic: true) }
            } else { movingSince = nil }
        }
    }

    private func tick() async {
        guard let journal, let session = journal.state.activeSession, session.id == sessionID else { return }
        let elapsed = session.elapsed(at: .now)
        if let reading = currentHR, Date.now.timeIntervalSince(reading.date) > 60 { currentHR = nil }
        if !session.isPaused {
            if elapsed >= session.totalSeconds {
                if !ended {
                    ended = true
                    journal.pauseSession()
                    coach.speak("Your planned workout is complete. Walk gently if you need to, then open EleRun to review and save. Well done for showing up.", priority: true)
                }
            } else { cue(session) }
            if journal.preferences.healthRequested == true && Date.now.timeIntervalSince(lastHeartQuery) >= 15 {
                lastHeartQuery = .now
                if let reading = await journal.health.currentHeartRate(), journal.state.activeSession?.id == sessionID,
                   journal.state.activeSession?.isPaused == false {
                    currentHR = reading
                    if recorder?.capture.heartRate.last?.date != reading.date { recorder?.capture.heartRate.append(reading) }
                }
            }
        }
        persist(force: false)
        await updateActivity(force: false)
    }

    private func cue(_ session: ActiveSession) {
        let phase = session.phase(at: .now)
        let remaining = phase.0.seconds - phase.1
        if lastPhase != phase.0.id {
            lastPhase = phase.0.id
            coach.transition(phase.0)
        } else if remaining <= 5 && remaining > 0 && !warned.contains(phase.0.id) {
            warned.insert(phase.0.id)
            coach.speak("Five seconds until your next phase.")
            coach.tone()
        } else if phase.0.seconds >= 60 && phase.1 >= phase.0.seconds / 2 && !halfway.contains(phase.0.id) {
            halfway.insert(phase.0.id)
            coach.tone()
        }
        let elapsed = session.elapsed(at: .now)
        if session.options?.encouragement == true && elapsed - lastEncouragement >= 180 && remaining > 25 {
            lastEncouragement = elapsed
            coach.encourage()
        }
    }

    func persist(force: Bool) {
        guard let journal, var session = journal.state.activeSession, session.id == sessionID,
              force || Date.now.timeIntervalSince(lastCheckpoint) >= 10 else { return }
        lastCheckpoint = .now
        session.capture = recorder?.capture ?? session.capture
        session.checkpoint = .now
        var next = journal.state
        next.activeSession = session
        if !journal.commit(next) { status = "Recording could not be checkpointed. Keep EleRun open and resolve the journal error before leaving." }
    }

    private func updateActivity(force: Bool) async {
        guard let journal, let session = journal.state.activeSession, session.id == sessionID else { return }
        let distance = session.options?.mode == .outdoor ? journal.preferences.units.distance(distanceMeters / 1000) : "Indoor · manual distance"
        await activity.synchronize(session, distance: distance, force: force)
    }

    func recordForReview() -> WorkoutRecord? {
        guard let journal, let session = journal.state.activeSession else { return nil }
        journal.pauseSession()
        persist(force: true)
        var capture = recorder?.capture ?? session.capture
        capture?.startedAt = session.startedAt
        capture?.finishedAt = .now
        capture?.recordedSeconds = session.elapsed(at: .now)
        let meters = capture?.distanceMeters ?? 0
        var record = WorkoutRecord(id: session.id, date: session.startedAt, title: session.plan?.title ?? session.kind.rawValue,
            seconds: session.elapsed(at: .now), distanceKM: meters > 0 ? meters / 1000 : nil, effort: .moderate)
        record.capture = capture
        record.endedAt = .now
        if let plan = session.plan { record.training = TrainingFeedback(stage: plan.stage, plannedSeconds: plan.totalSeconds) }
        return record
    }

    func stop() {
        loop?.cancel()
        loop = nil
        gps.stop()
        coach.stop()
        if #available(iOS 26, *), let background = backgroundSession as? BackgroundWorkoutSession { background.end() }
        backgroundSession = nil
        let oldSessionID = sessionID
        sessionID = nil
        recorder = nil
        currentHR = nil
        currentSpeed = nil
        stationarySince = nil
        movingSince = nil
        if let oldSessionID { Task { await activity.end(sessionID: oldSessionID.uuidString) } }
    }
}
