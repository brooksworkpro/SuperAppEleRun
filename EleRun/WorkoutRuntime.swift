import Foundation
import CoreLocation
import Observation

@MainActor @Observable
final class WorkoutRuntime {
    let gps = WorkoutGPS()
    let motion = WorkoutMotion()
    @ObservationIgnored private var lastLocation: CLLocation?
    // Display-only freshness for the live pace fallback; capture is unchanged.
    var currentSpeedDate: Date? { lastLocation?.timestamp }
    var distanceMeters: Double = 0
    private(set) var ghost: RouteGhost?
    func compare(with route: RouteGhost, session: ActiveSession) {
        guard session.id == sessionID, session.options?.mode == .outdoor else { return }
        ghost = route
    }
    func removeGhost() { ghost = nil }
    func ghostReading(at date: Date) -> RouteGhost.Reading? {
        guard let ghost else { return nil }
        guard let recorder, !recorder.isGap else { return .waiting }
        return ghost.reading(recorder.capture, at: date)
    }
    var currentSpeed: Double?
    var currentHR: HeartReading?
    /// This workout has received live heart rate (from the Apple Watch, or the iOS 26+ workout session).
    private(set) var liveHeartRate = false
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
    /// The Apple Watch link for this workout, when a paired watch has EleRun.
    @ObservationIgnored private var watchToken: UUID?
    /// The watch didn't start or dropped: the iPhone's own sources run.
    @ObservationIgnored private var watchFallback = false
    @ObservationIgnored private var lastPhase: Int?
    @ObservationIgnored private var lastCheckpoint = Date.distantPast
    @ObservationIgnored private var lastEncouragement: Double = 0
    @ObservationIgnored private var announcedHalfway = false
    @ObservationIgnored private var announcedLastMinute = false
    @ObservationIgnored private var lastHeartQuery = Date.distantPast
    @ObservationIgnored private var heartQuery: Task<Void, Never>?
    @ObservationIgnored private var warned: Set<Int> = []
    @ObservationIgnored private var ended = false
    @ObservationIgnored private var stationarySince: Date?
    @ObservationIgnored private var movingSince: Date?
    @ObservationIgnored private var manualGraceUntil: Date = .distantPast
    private static let audioFailureStatus = "Audio unavailable. Check volume and output in Control Center."

    init(journal: EleRunStore) {
        self.journal = journal
        gps.onLocation = { [weak self] in self?.received($0) }
        gps.onGap = { [weak self] in
            self?.recorder?.gap()
            self?.lastLocation = nil
        }
        gps.onStandstill = { [weak self] in self?.recorder?.standstill() }
        motion.onChange = { [weak self] in self?.detectStop() }
        coach.onFailure = { [weak self] error in
            NSLog("EleRun workout cue failed: %@", error as NSError)
            self?.status = Self.audioFailureStatus
        }
        coach.onSuccess = { [weak self] in
            guard let self, status == Self.audioFailureStatus else { return }
            status = nil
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
        // A session prepared on the setup screen carries into the workout it starts.
        let prepared = sessionID == nil ? backgroundSession : nil
        backgroundSession = nil
        stop()
        backgroundSession = prepared
        sessionID = session.id
        lastCheckpoint = .distantPast
        lastHeartQuery = .distantPast
        manualGraceUntil = .distantPast
        recorder = RouteRecorder(capture: session.capture ?? WorkoutCapture(mode: session.options?.mode ?? .indoor))
        distanceMeters = recorder?.capture.distanceMeters ?? 0
        liveHeartRate = recorder?.capture.liveHeartRate == true
        let memory: CoachMemory
        if let journal, let plan = session.plan, !journal.safetyHold {
            memory = CoachMemory(plan: plan, history: journal.state.workouts, before: session.startedAt, isDemo: journal.state.isDemo)
        } else { memory = .init() }
        coach.begin(session.options ?? WorkoutOptions(mode: .indoor, voice: false, autoPause: false),
                    plan: session.plan, memory: memory)
        lastPhase = nil
        lastEncouragement = session.elapsed(at: .now)
        announcedHalfway = lastEncouragement >= session.totalSeconds / 2
        announcedLastMinute = lastEncouragement >= session.totalSeconds - 60
        ended = false
        warned.removeAll()
        status = session.recovered == true ? "Restored paused at the last checkpoint. Resume to continue." : nil
        NSLog("EleRun workout runtime attached (%@).", session.options?.mode.rawValue ?? "Indoor")
        loop = Task { [weak self] in
            // Finish constructing and saving the session before touching optional services.
            await Task.yield()
            guard self?.sessionID == session.id else { return }
            if !session.isPaused { self?.startSensors(session) }
            while !Task.isCancelled {
                await self?.tick()
                do { try await Task.sleep(for: .seconds(1)) } catch { break }
            }
        }
    }

    func prepareBackgroundCoaching() async {
        guard let journal, journal.workoutOptions.mode == .indoor else { return }
        if #available(iOS 26, *) {
            await BackgroundWorkoutSession.requestAccess(health: journal.health.store,
                                                         heartRate: journal.preferences.healthRequested != false)
        }
    }

    /// iOS 26+: prepares the workout session while the setup screen is open, so a heart rate
    /// sensor can connect before Start. Ended if the screen closes without a workout.
    func prepareLiveSession(kind: WorkoutKind) {
        guard #available(iOS 26, *), let journal, journal.state.activeSession == nil, sessionID == nil else { return }
        let background = (backgroundSession as? BackgroundWorkoutSession) ?? BackgroundWorkoutSession()
        background.prepare(health: journal.health.store, setup: liveSetup(kind: kind, mode: journal.workoutOptions.mode))
        backgroundSession = background
    }

    /// True when there was one to end.
    @discardableResult
    func endPreparedLiveSession() -> Bool {
        guard sessionID == nil, backgroundSession != nil else { return false }
        endPhoneSession()
        return true
    }

    @available(iOS 26, *)
    private func liveSetup(kind: WorkoutKind, mode: RecordingMode) -> BackgroundWorkoutSession.Setup {
        .init(mode: mode, walking: kind == .walk, heartRate: journal?.preferences.healthRequested != false)
    }

    private func startSensors(_ session: ActiveSession) {
        if session.options?.mode == .outdoor {
            gps.start()
            if session.options?.autoPause == true { motion.start() }
        }
        // Heart rate source order: the Apple Watch, then the iOS 26+ session's sensor, then the
        // Apple Health lookup. While the watch runs, the iPhone's own session waits, prepared.
        updateWatch(session)
        if watchToken == nil || watchFallback { startPhoneSession(session) }
    }

    /// A paired Watch may finish activating after the runner has already tapped Start.
    private func updateWatch(_ session: ActiveSession) {
        if watchToken == nil, !session.isPaused, !ended, journal?.preferences.healthRequested != false,
           WatchWorkoutLink.shared.watchAppInstalled {
            watchToken = WatchWorkoutLink.shared.begin(walking: session.kind == .walk,
                                                       outdoor: session.options?.mode == .outdoor,
                                                       handlers: watchHandlers(session.id))
        }
        if let watchToken { WatchWorkoutLink.shared.update(watchStatus(session, at: .now), token: watchToken) }
    }

    private func startPhoneSession(_ session: ActiveSession) {
        if #available(iOS 26, *), let journal {
            let mode = session.options?.mode ?? .indoor
            let background = (backgroundSession as? BackgroundWorkoutSession) ?? BackgroundWorkoutSession()
            background.onFailure = { [weak self] in
                // Outdoors, GPS keeps cues going; only indoor coaching needs this session.
                if mode == .indoor { self?.status = "Indoor background access unavailable. Keep EleRun open for cues." }
            }
            background.onHeartRate = { [weak self] in self?.receiveLiveHeartRate($0) }
            background.start(health: journal.health.store, setup: liveSetup(kind: session.kind, mode: mode))
            backgroundSession = background
        }
    }

    private func endPhoneSession() {
        if #available(iOS 26, *), let background = backgroundSession as? BackgroundWorkoutSession { background.end() }
        backgroundSession = nil
    }

    private func watchHandlers(_ id: UUID) -> WatchWorkoutLink.Handlers {
        .init(
            reading: { [weak self] in self?.receiveLiveHeartRate($0) },
            useWatch: { [weak self] in
                guard let self, sessionID == id else { return }
                watchFallback = false
                endPhoneSession()
            },
            useIPhoneSources: { [weak self] in
                guard let self, sessionID == id else { return }
                watchFallback = true
                if let session = journal?.state.activeSession, session.id == id, !session.isPaused { startPhoneSession(session) }
            },
            setPaused: { [weak self] paused in
                // Pause and resume from the watch, exactly like the iPhone's button.
                guard let self, sessionID == id, !ended else { return }
                journal?.setSessionPaused(paused, automatic: false)
            })
    }

    private func endWatch() {
        if let watchToken { WatchWorkoutLink.shared.end(watchToken) }
        watchToken = nil
        watchFallback = false
    }

    /// What the watch shows: the phase, its time left, active time, pause state and the
    /// hard-effort target (only when the iPhone shows it too).
    private func watchStatus(_ session: ActiveSession, at now: Date) -> WatchLink.Status {
        let elapsed = session.elapsed(at: now)
        let completed = elapsed >= session.totalSeconds
        let (phase, into) = session.phase(at: now)
        let kindStyle: WatchLink.Style = switch phase.resolvedKind {
        case .warmUp: .warmUp
        case .walk: .walk
        case .jog: .jog
        case .coolDown: .coolDown
        }
        let style: WatchLink.Style = completed ? .done : phase.isHard ? .hard : kindStyle
        var target: WatchLink.Target?
        if !completed, phase.isHard, let journal, journal.preferences.medicationAffectsHeartRate != true {
            let range = LiveHeartRate.target(age: journal.profile.currentAge())
            target = .init(lower: range.lowerBound, upper: range.upperBound)
        }
        let expedition: WatchLink.Expedition?
        if !completed, session.options?.mode == .outdoor, let journal {
            expedition = journal.expeditions.wristExpedition(capture: recorder?.capture, units: journal.preferences.units)
        } else {
            expedition = nil
        }
        return .init(phase: completed ? "Done" : phase.title, style: style, phaseNumber: completed ? -1 : phase.id,
                     phaseSecondsLeft: completed ? nil : max(0, phase.seconds - into),
                     elapsed: min(elapsed, session.totalSeconds), paused: session.isPaused && !completed,
                     canPause: !completed, target: target,
                     haptics: journal?.preferences.hapticsEnabled ?? true, sentAt: now,
                     plan: completed ? nil : session.wristPlan(for: phase), expedition: expedition)
    }

    func coachingChanged(_ session: ActiveSession) {
        guard session.id == sessionID else { attach(to: session); return }
        guard let options = session.options else { return }
        coach.updateCoaching(options)
    }

    func autoPauseChanged(_ session: ActiveSession) {
        guard session.id == sessionID, session.options?.mode == .outdoor else { return }
        stationarySince = nil
        movingSince = nil
        if session.options?.autoPause == true, !ended,
           session.elapsed(at: .now) < session.totalSeconds,
           !session.isPaused || session.autoPaused == true {
            motion.start()
        } else {
            motion.stop()
        }
        Task { await updateActivity(force: true) }
    }

    func pauseChanged(_ session: ActiveSession, manual: Bool) {
        guard session.id == sessionID else { attach(to: session); return }
        recorder?.gap(qualityIssue: false)
        currentSpeed = nil
        lastLocation = nil
        currentHR = nil
        stationarySince = nil
        movingSince = nil
        // The checkpoint already contains the clock and its matching boundary.
        if let pauses = session.capture?.pauses { recorder?.capture.pauses = pauses }
        if session.isPaused {
            updateWatch(session)
            if session.autoPaused != true { gps.stop(); motion.stop() }
            if !ended {
                coach.pause(automatic: session.autoPaused == true)
            }
        } else {
            if session.elapsed(at: .now) < session.totalSeconds { ended = false }
            if manual { manualGraceUntil = .now.addingTimeInterval(5); coach.resumePermission(); status = nil }
            startSensors(session)
            coach.resume(automatic: !manual)
        }
        if #available(iOS 26, *), let background = backgroundSession as? BackgroundWorkoutSession {
            // Keep motion monitoring alive during automatic stops so it can resume.
            background.setPaused(session.isPaused && session.autoPaused != true)
        }
        persist(force: true)
        Task { await updateActivity(force: true) }
    }

    private func received(_ location: CLLocation) {
        guard let journal, let session = journal.state.activeSession, session.id == sessionID else { return }
        guard !session.isPaused || session.autoPaused == true,
              location.timestamp >= (session.resumedAt ?? recorder?.capture.pauses.last?.start ?? session.startedAt),
              location.timestamp <= .now, location.timestamp > (lastLocation?.timestamp ?? .distantPast) else { return }
        lastLocation = location
        detectStop()
        guard let updated = journal.state.activeSession, updated.id == session.id,
              updated.acceptsLiveSample(at: location.timestamp, now: .now) else { return }
        recorder?.accept(location, elapsed: updated.elapsed(at: location.timestamp), phase: updated.phase(at: location.timestamp).0.title)
        distanceMeters = recorder?.capture.distanceMeters ?? 0
        currentSpeed = recorder?.speed
        persist(force: false)
    }

    private func detectStop() {
        guard let session = journal?.state.activeSession, session.id == sessionID,
              session.options?.mode == .outdoor, session.options?.autoPause == true,
              !ended, Date.now >= manualGraceUntil,
              session.elapsed(at: .now) >= 5, session.elapsed(at: .now) < session.totalSeconds else { return }
        let now = Date.now
        if !session.isPaused {
            // Positive hardware still/no-step evidence is the primary signal.
            // GPS drift, low accuracy or missing fixes must never veto a stop.
            if motion.stopped {
                stationarySince = stationarySince ?? now
                if let since = stationarySince, now.timeIntervalSince(since) >= 3 {
                    NSLog("EleRun auto-pause: confirmed motion stop after grace period.")
                    journal?.setSessionPaused(true, automatic: true)
                }
            } else { stationarySince = nil }
        } else if session.autoPaused == true {
            let gpsMoving = lastLocation.map {
                now.timeIntervalSince($0.timestamp) < 5 && $0.horizontalAccuracy >= 0
                    && $0.horizontalAccuracy <= 20 && $0.speed >= 0.8
                    && $0.speedAccuracy >= 0 && $0.speedAccuracy <= 1
            } ?? false
            if motion.onFoot || (gpsMoving && !motion.stopped) {
                movingSince = movingSince ?? now
                if let since = movingSince, now.timeIntervalSince(since) >= 2 {
                    NSLog("EleRun auto-pause: movement confirmed; resuming.")
                    journal?.setSessionPaused(false, automatic: true)
                }
            } else { movingSince = nil }
        }
    }

    private func tick() async {
        motion.refresh()
        detectStop()
        guard let journal, let session = journal.state.activeSession, session.id == sessionID else { return }
        let elapsed = session.elapsed(at: .now)
        if let reading = currentHR, Date.now.timeIntervalSince(reading.date) > 60 { currentHR = nil }
        if !session.isPaused {
            if session.options?.mode == .outdoor { gps.startIfAllowedNow() }
            if elapsed >= session.totalSeconds {
                if !ended {
                    ended = true
                    coach.finish()
                    journal.pauseSession()
                }
            } else { cue(session) }
        }
        guard !Task.isCancelled, let latest = journal.state.activeSession,
              latest.id == session.id, latest.id == sessionID else { return }
        updateWatch(latest)
        // A slow or locked Health store must not hold up the watch, timer or cues.
        if !latest.isPaused, journal.preferences.healthRequested == true,
           heartQuery == nil, Date.now.timeIntervalSince(lastHeartQuery) >= 15 {
            lastHeartQuery = .now
            let id = latest.id
            heartQuery = Task { [weak self, weak journal] in
                let reading = await journal?.health.currentHeartRate()
                guard !Task.isCancelled, let self, sessionID == id else { return }
                heartQuery = nil
                guard let reading, let active = journal?.state.activeSession, active.id == id,
                      active.acceptsLiveSample(at: reading.date, now: .now), (30...240).contains(reading.bpm)
                else { return }
                record(reading)
            }
        }
        persist(force: false)
        await updateActivity(force: false)
    }

    /// A live reading from the Apple Watch or the iOS 26+ workout session. Only real readings
    /// while the workout runs.
    func receiveLiveHeartRate(_ reading: HeartReading) {
        guard let session = journal?.state.activeSession, session.id == sessionID, !session.isPaused,
              session.elapsed(at: .now) < session.totalSeconds,
              session.acceptsLiveSample(at: reading.date, now: .now),
              reading.bpm.isFinite, (30...240).contains(reading.bpm) else { return }
        liveHeartRate = true
        recorder?.capture.liveHeartRate = true
        record(reading)
    }

    /// Keeps each sample once (it can arrive live and from Apple Health) and shows the newest.
    private func record(_ reading: HeartReading) {
        if currentHR.map({ reading.date > $0.date }) ?? true { currentHR = reading }
        guard let readings = recorder?.capture.heartRate, !LiveHeartRate.contains(readings, reading) else { return }
        recorder?.capture.heartRate.append(reading)
        if let last = readings.last, last.date > reading.date { recorder?.capture.heartRate.sort { $0.date < $1.date } }
    }

    private func cue(_ session: ActiveSession) {
        let phase = session.phase(at: .now)
        let remaining = phase.0.seconds - phase.1
        if lastPhase != phase.0.id {
            let opening = lastPhase == nil && session.recovered != true &&
                session.phases.first?.id == phase.0.id && phase.1 <= 3
            lastPhase = phase.0.id
            coach.transition(phase.0, firstWarmUpRemaining: opening ? remaining : nil)
            // Keep the three-minute encouragement clock across short repeats.
            return
        } else if remaining <= 12 && remaining > 7 && !warned.contains(phase.0.id) {
            warned.insert(phase.0.id)
            coach.upcomingChange(secondsUntilChange: remaining)
            return
        }
        let elapsed = session.elapsed(at: .now)
        let halfway = session.totalSeconds / 2
        let left = session.totalSeconds - elapsed
        // Reserve the final 35 seconds and first 15 seconds of every segment.
        // A progress cue or encouragement must not crowd its warning/transition.
        if session.options?.chatty == true && !phase.0.isHard && remaining > 35 && phase.1 >= 15 {
            if !announcedHalfway && elapsed >= halfway {
                if elapsed - halfway > 5 { announcedHalfway = true }
                else if coach.progress(.halfway) { announcedHalfway = true; lastEncouragement = elapsed }
            }
            if !announcedLastMinute && left <= 60 {
                if left < 55 { announcedLastMinute = true }
                else if coach.progress(.oneMinute) { announcedLastMinute = true; lastEncouragement = elapsed }
            }
            // Recorded encouragement asks for an easy pace: never during a hard effort.
            if elapsed - lastEncouragement >= 180 {
                lastEncouragement = elapsed
                let prior = session.phases.prefix { $0.id != phase.0.id }.last
                coach.encourage(phase: phase.0, adjustment: session.plan?.adjustment,
                                uphill: isClimbing, recovering: prior?.isHard == true)
            }
        }
    }

    private var isClimbing: Bool {
        guard let points = recorder?.capture.points.suffix(6),
              let first = points.first, let last = points.last,
              first.segment == last.segment, last.date.timeIntervalSince(first.date) <= 60,
              let start = first.altitude, let finish = last.altitude else { return false }
        return finish - start >= 3
    }

    func persist(force: Bool) {
        guard let journal, var session = journal.state.activeSession, session.id == sessionID,
              force || Date.now.timeIntervalSince(lastCheckpoint) >= 10 else { return }
        session.capture = recorder?.capture ?? session.capture
        session.checkpoint = .now
        if journal.checkpointSession(session) { lastCheckpoint = .now }
        else { status = "Couldn’t save the checkpoint. Keep EleRun open; resolve the save error." }
    }

    /// A checkpoint the store accepted couldn't be written: try again on the next update.
    func checkpointNotWritten(_ id: UUID) {
        guard id == sessionID else { return }
        lastCheckpoint = .distantPast
        status = "Couldn’t save the checkpoint. Keep EleRun open; resolve the save error."
    }

    private func updateActivity(force: Bool) async {
        guard let journal, let session = journal.state.activeSession, session.id == sessionID else { return }
        let distance = session.options?.mode == .outdoor
            ? WorkoutDistanceReading(kilometers: distanceMeters / 1000, units: journal.preferences.units).text
            : "Indoor · manual distance"
        await activity.synchronize(session, distance: distance, force: force)
    }

    func recordForReview() -> WorkoutRecord? {
        guard let journal, let session = journal.state.activeSession else { return nil }
        if !ended { ended = true; coach.finish() }
        journal.pauseSession()
        guard let stopped = journal.state.activeSession, stopped.id == session.id, stopped.isPaused else { return nil }
        let end = Date.now
        let activeSeconds = stopped.elapsed(at: end)
        endWatch()
        recorder?.finishElevation()
        persist(force: true)
        var capture = recorder?.capture ?? session.capture
        capture?.startedAt = session.startedAt
        capture?.finishedAt = end
        capture?.recordedSeconds = activeSeconds
        var record = WorkoutRecord(id: session.id, date: session.startedAt, title: session.plan?.title ?? session.kind.rawValue,
            seconds: activeSeconds, distanceKM: capture?.recordedDistanceKM, effort: .moderate)
        record.capture = capture
        record.endedAt = end
        if let plan = session.plan {
            record.training = TrainingFeedback(stage: plan.stage, plannedSeconds: plan.totalSeconds, plan: plan)
        }
        return record
    }

    func stop() {
        loop?.cancel()
        loop = nil
        heartQuery?.cancel()
        heartQuery = nil
        gps.stop()
        motion.stop()
        lastLocation = nil
        coach.stop()
        endPhoneSession()
        endWatch()
        let oldSessionID = sessionID
        sessionID = nil
        ghost = nil
        recorder = nil
        currentHR = nil
        liveHeartRate = false
        currentSpeed = nil
        stationarySince = nil
        movingSince = nil
        if let oldSessionID { Task { await activity.end(sessionID: oldSessionID.uuidString) } }
    }
}
