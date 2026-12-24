import AVFoundation
import CoreLocation
import Foundation
import HealthKit
import Observation
import WatchConnectivity
import WatchKit

/// One prepared plan and a durable outbox. Only a journal acknowledgement
/// removes an outgoing file. Disk work is ordered separately from the timer.
@MainActor @Observable
final class OfflineRun: NSObject {
    static let shared = OfflineRun()
    var prepared: OfflinePlan?
    var run: OfflineRecording?
    var saving = false
    var starting = false
    var interrupted = false
    var pending = 0
    var message: String?
    var gpsNote: String?
    var audioNote: String?
    var muted = false
    var expectedID: String?
    private var cancelledThrough: Date?
    private let consumedKey = "EleRun.Watch.consumedPlan"
    func allowed(_ plan: OfflinePlan) -> Bool {
        !blocked && subscribed && !plan.cancelled(through: cancelledThrough) &&
            plan.allowed(expectedID: expectedID, pairedOwner: owner,
                         consumed: UserDefaults.standard.string(forKey: consumedKey))
    }
    var owner: UUID?
    var blocked = false
    /// Counts only at the start: a workout under way always finishes and saves.
    var subscribed: Bool { subscribedUntil.map { .now < $0 } ?? false }
    private var subscribedUntil: Date?
    var haptics = true
    var localFiles: [URL] = []
    var hasVoice: Bool { !clips.isEmpty }
    func reloadHistory() {
        localFiles = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "local" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
    func deleteLocal(_ file: URL) {
        guard localFiles.contains(file) else { return }
        do { try FileManager.default.removeItem(at: file); reloadHistory() }
        catch { message = "Couldn’t remove that workout." }
    }
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let gps = CLLocationManager()
    @ObservationIgnored private var anchor: CLLocation?
    @ObservationIgnored private var signal = RouteSignal()
    @ObservationIgnored private var segment = 0
    @ObservationIgnored private var elevation = RouteElevationTracker()
    @ObservationIgnored private var movement = WristMotion()
    @ObservationIgnored private var lastPhase = -1
    @ObservationIgnored private var lastWrite = Date.distantPast
    @ObservationIgnored private var lastResume = Date.distantPast
    @ObservationIgnored private var lastFix: Date?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var clips: [String: Data] = [:]
    @ObservationIgnored private let disk = DispatchQueue(label: "EleRun.watch.files", qos: .utility)
    private let folder = URL.applicationSupportDirectory.appendingPathComponent("WatchWorkouts", isDirectory: true)
    private var planFile: URL { folder.appendingPathComponent("plan.json") }
    private var checkpoint: URL { folder.appendingPathComponent("active.json") }
    private func result(_ id: UUID) -> URL? {
        outbox.first { $0.lastPathComponent.hasSuffix(".\(id).result") }
    }
    private var outbox: [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "result" }
    }

    func connect() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let raw = try? Data(contentsOf: planFile) {
                prepared = try? JSONDecoder().decode(OfflinePlan.self, from: raw)
            }
            if FileManager.default.fileExists(atPath: checkpoint.path) {
                let saved = try JSONDecoder().decode(OfflineRecording.self, from: Data(contentsOf: checkpoint))
                if !FileManager.default.fileExists(atPath: folder.appendingPathComponent(saved.savedFilename).path) {
                    run = saved
                    interrupted = true
                    message = "Recovered up to the last checkpoint. Save this part or discard it."
                } else { try? FileManager.default.removeItem(at: checkpoint) }
            }
        } catch {
            message = "Couldn’t open the last workout. Its file is preserved."
        }
        pending = outbox.count
        NotificationCenter.default.addObserver(self, selector: #selector(routeChanged(_:)),
            name: AVAudioSession.routeChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(interruption(_:)),
            name: AVAudioSession.interruptionNotification, object: nil)
        gps.delegate = self
        gps.activityType = .fitness
        gps.desiredAccuracy = kCLLocationAccuracyBest
        reloadHistory()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    @objc nonisolated private func routeChanged(_ note: Notification) {
        guard let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
        Task { @MainActor in self.stopForAudio("Headphones disconnected. Resume when ready.") }
    }

    @objc nonisolated private func interruption(_ note: Notification) {
        guard let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              type == AVAudioSession.InterruptionType.began.rawValue else { return }
        Task { @MainActor in self.stopForAudio("Audio interrupted. Resume when ready.") }
    }

    private func stopForAudio(_ text: String) {
        guard run != nil, !clips.isEmpty, !muted, !saving, !interrupted else { return }
        setPaused(true)
        audioNote = text
    }

    func receive(_ data: Data) {
        guard let next = try? JSONDecoder().decode(OfflinePlan.self, from: data),
              !next.quickStart, next.owner != nil, !next.cancelled(through: cancelledThrough),
              next.id.uuidString != UserDefaults.standard.string(forKey: consumedKey),
              next.isUsable(at: .now), next.created > (prepared?.created ?? .distantPast),
              result(next.id) == nil,
              next.id != run?.plan.id else { return }
        do {
            try data.write(to: planFile, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            prepared = next
            message = nil
        } catch { message = "Couldn’t store the plan. Send it from iPhone again." }
    }

    func sync() {
        pending = outbox.count
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        let context = session.receivedApplicationContext
        cancelledThrough = context["cancelledThrough"] as? Date
        expectedID = context["offlinePlan"] as? String
        owner = (context["owner"] as? String).flatMap(UUID.init(uuidString:))
        blocked = context["blocked"] as? Bool ?? false
        subscribedUntil = context[WatchLink.subscribedUntil] as? Date
        haptics = context["haptics"] as? Bool ?? true
        if context["erase"] as? Bool == true {
            for transfer in session.outstandingFileTransfers { transfer.cancel() }
            for file in outbox { try? FileManager.default.removeItem(at: file) }
            pending = outbox.count
        }
        if prepared?.cancelled(through: cancelledThrough) == true || prepared?.isUsable(at: .now) == false {
            prepared = nil
            try? FileManager.default.removeItem(at: planFile)
        }
        let outstanding = session.outstandingFileTransfers
        for transfer in outstanding where transfer.file.metadata?["kind"] as? String == "result" {
            if owner == nil || transfer.file.metadata?["owner"] as? String != owner?.uuidString {
                transfer.cancel()
            }
        }
        guard let owner else { return }
        let sent = Set(outstanding.compactMap { $0.file.metadata?["id"] as? String })
        for file in outbox {
            guard let id = OfflineRecording.deliveryID(file.lastPathComponent, to: owner) else {
                message = "A saved workout belongs to another iPhone profile and won’t sync."
                continue
            }
            if !sent.contains(id.uuidString) {
                session.transferFile(file, metadata: ["kind": "result", "owner": owner.uuidString, "id": id.uuidString])
            }
        }
    }

    static let subscribeText = "Workouts here need your EleRun subscription. Open EleRun on your iPhone."

    func start(quick: OfflinePlan? = nil) async {
        guard subscribed else { message = Self.subscribeText; return }
        guard !starting, !blocked, run == nil, let plan = quick ?? prepared, plan.isUsable(at: .now),
              allowed(plan), !WatchWorkoutManager.shared.active,
              !FileManager.default.fileExists(atPath: checkpoint.path) else {
            message = "Send a current workout from iPhone first."
            return
        }
        starting = true
        defer { starting = false }
        if plan.outdoor, gps.authorizationStatus == .notDetermined {
            gps.requestWhenInUseAuthorization()
            message = "Allow location, then tap Start again."
            return
        }
        if plan.outdoor, gps.authorizationStatus == .denied || gps.authorizationStatus == .restricted {
            message = "Location off. Enable it for GPS or send an indoor workout."
            return
        }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = plan.walking ? .walking : .running
        configuration.locationType = plan.outdoor ? .outdoor : .indoor
        let manager = WatchWorkoutManager.shared
        await manager.start(configuration, offline: true)
        guard manager.independent, manager.active else { message = "Check workout access in Health and try again."; return }
        guard allowed(plan), plan.isUsable(at: .now) else {
            manager.end()
            message = "Plan changed. Review it before starting."
            return
        }
        let start = Date.now
        let recording = OfflineRecording(plan: plan, start: start)
        do {
            try JSONEncoder().encode(recording).write(to: checkpoint, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            manager.end()
            message = "Watch storage unavailable. The workout didn’t start."
            return
        }
        run = recording
        clips = plan.clips
        interrupted = false
        lastPhase = -1
        lastWrite = start
        lastResume = start
        movement = WristMotion()
        elevation = RouteElevationTracker()
        anchor = nil
        signal = RouteSignal()
        segment = 0
        message = nil
        audioNote = nil
        muted = false
        gpsNote = plan.outdoor ? "Finding GPS…" : nil
        if plan.outdoor { followRoute(true) }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                do { try await Task.sleep(for: .seconds(1)) } catch { break }
            }
        }
    }

    func add(_ reading: WatchLink.Reading) {
        guard !saving, !interrupted, let clock = run?.clock, clock.current == nil,
              reading.date >= (clock.breaks.last?.end ?? clock.started),
              reading.date > (run?.readings.last?.date ?? .distantPast),
              reading.date <= .now, (30...240).contains(reading.bpm) else { return }
        run?.readings.append(reading)
    }

    private func tick() {
        guard !saving, !interrupted, let plan = run?.plan, let clock = run?.clock,
              clock.current == nil else { return }
        let now = Date.now
        run?.through = now
        let elapsed = clock.elapsed(at: now)
        if let step = plan.phase(at: elapsed) {
            if lastPhase != step.index {
                let style = plan.steps[step.index].style
                let priorHard = lastPhase >= 0 && plan.steps[lastPhase].style == .hard
                lastPhase = step.index
                if plan.haptics { WKInterfaceDevice.current().play(style == .hard || priorHard ? .notification : .directionUp) }
                if style != .hard {
                    let cue = style == .walk && step.index == 0 ? "easy" : style.rawValue
                    let opening = step.index == 0 && style == .warmUp && elapsed <= 3 &&
                        step.left >= 35 && clips["opening"] != nil
                    speak(opening ? "opening" : cue)
                }
            }
            if plan.outdoor, let lastFix, now.timeIntervalSince(lastFix) > 15 { gap() }
            if now.timeIntervalSince(lastWrite) >= 12 { checkpointNow() }
        } else {
            setPaused(true)
            if plan.haptics { WKInterfaceDevice.current().play(.success) }
            speak("done")
        }
    }

    func setPaused(_ pause: Bool, automatic: Bool = false) {
        guard !interrupted, !saving, let clock = run?.clock, let plan = run?.plan else { return }
        let now = Date.now
        if pause {
            guard clock.current == nil || (!automatic && clock.current?.automatic == true) else { return }
            run?.clock.pause(at: now, automatic: automatic)
            if player != nil { releaseAudio() }
            if clock.current == nil { boundary() }
            if !automatic && plan.outdoor { followRoute(false) }
        } else {
            guard let stop = clock.current, !automatic || stop.automatic,
                  clock.elapsed(at: now) < plan.duration else { return }
            run?.clock.resume(at: now)
            if plan.outdoor && !stop.automatic {
                gpsNote = "Finding GPS…"
                followRoute(true)
            }
            lastResume = now
            audioNote = nil
        }
        movement = WristMotion()
        run?.through = now
        checkpointNow()
    }

    private func checkpointNow() {
        guard let snapshot = run else { return }
        lastWrite = .now
        let url = checkpoint
        disk.async {
            do {
                try JSONEncoder().encode(snapshot).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            } catch {
                Task { @MainActor in OfflineRun.shared.message = "Watch checkpoint failed. Check storage space." }
            }
        }
    }

    func sessionEnded() {
        guard run != nil, !saving else { return }
        setPaused(true)
        followRoute(false)
        loop?.cancel()
        interrupted = true
        message = "Watch session ended. Save your recorded activity."
    }

    func finish(discard: Bool, feeling: WorkoutFeeling? = nil) async {
        guard !saving, run != nil else { return }
        if !interrupted { setPaused(true) }
        guard var record = run else { return }
        saving = true
        defer { saving = false }
        record.clock.resume(at: record.through)
        record.feeling = feeling
        if !discard, !record.valid(at: .now) {
            message = "Couldn’t verify this recording. It’s still on your Watch."
            return
        }
        let output = folder.appendingPathComponent(record.savedFilename)
        let active = checkpoint
        let final = record
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                disk.async {
                    do {
                        if !discard {
                            try JSONEncoder().encode(final).write(to: output, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                        }
                        if FileManager.default.fileExists(atPath: active.path) { try FileManager.default.removeItem(at: active) }
                        continuation.resume()
                    } catch { continuation.resume(throwing: error) }
                }
            }
        } catch { message = "Couldn’t finish saving. Your workout is still here."; return }
        loop?.cancel()
        followRoute(false)
        player?.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        WatchWorkoutManager.shared.end()
        if !record.plan.quickStart { UserDefaults.standard.set(record.plan.id.uuidString, forKey: consumedKey) }
        if prepared?.id == record.plan.id {
            try? FileManager.default.removeItem(at: planFile)
            prepared = nil
        }
        run = nil
        clips = [:]
        message = discard ? "Workout discarded" : "Saved on Watch"
        reloadHistory()
        sync()
    }

    func acknowledge(_ key: String) {
        guard let id = UUID(uuidString: key), let file = result(id) else { return }
        do { try FileManager.default.removeItem(at: file) }
        catch { message = "Synced to iPhone. Retry to clear the Watch copy."; return }
        pending = outbox.count
        if pending == 0 { message = "Workout synced to iPhone" }
    }

    private func speak(_ cue: String) {
        guard !muted, let data = clips[cue], let plan = run?.plan else { return }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playback, mode: .default, options: [.duckOthers])
            try audio.setActive(true)
            let clip = try AVAudioPlayer(data: data)
            clip.delegate = self
            clip.volume = Float(plan.volume)
            player = clip
            if !clip.play() {
                releaseAudio()
                audioNote = "Audio unavailable"
            }
        } catch { releaseAudio(); audioNote = "Audio unavailable" }
    }

    func releaseAudio() {
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// GPS goes on with the wrist down, only while an outdoor workout records. Without the watch
    /// app's location background mode in project.yml, turning this on stops the app.
    private func followRoute(_ on: Bool) {
        gps.allowsBackgroundLocationUpdates = on
        if on { gps.startUpdatingLocation() } else { gps.stopUpdatingLocation() }
    }

    private func boundary() {
        lastFix = nil
        signal.reset()
        anchor = nil
        segment += 1
        elevation.gap()
        run?.elevation = elevation.totals
    }

    private func gap() {
        if anchor != nil { run?.gaps += 1; boundary() }
        gpsNote = "Waiting for GPS"
    }

    func fix(_ location: CLLocation) {
        guard !saving, !interrupted, let plan = run?.plan, plan.outdoor, let clock = run?.clock else { return }
        let date = location.timestamp
        guard clock.current?.automatic != false, date >= (clock.current?.start ?? lastResume),
              date <= .now, date.timeIntervalSinceNow >= -15,
              location.horizontalAccuracy >= 0, location.horizontalAccuracy <= 35,
              CLLocationCoordinate2DIsValid(location.coordinate) else { return }
        guard date > (lastFix ?? .distantPast) else { return }
        lastFix = date
        let speed = location.speedAccuracy >= 0 && location.speedAccuracy <= 1.5 && location.speed >= 0 ? location.speed : nil
        if plan.autoPause, date.timeIntervalSince(lastResume) >= 8,
           let change = movement.observe(speed: speed, at: date, clock: clock) {
            setPaused(change == .pause, automatic: true)
            return
        }
        guard clock.current == nil, date > (run?.points.last?.date ?? .distantPast),
              (run?.points.count ?? 0) < 14_400 else { return }
        let elapsed = clock.elapsed(at: date)
        guard let step = plan.phase(at: elapsed) else { return }
        let before = run?.distance ?? 0
        var total = before
        if let anchor {
            if signal.check(location, from: anchor) != .follows || (speed ?? 0) >= 8 { gap(); lastFix = date }
            else {
                let meters = location.distance(from: anchor)
                guard meters >= max(2, (location.horizontalAccuracy + anchor.horizontalAccuracy) * 0.15) else { return }
                total += meters
            }
        }
        self.anchor = location
        gpsNote = nil
        let phase = plan.steps[step.index].title
        let altitude = (0...10).contains(location.verticalAccuracy) && location.altitude.isFinite ? location.altitude : nil
        let point = RoutePoint(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
            altitude: altitude, accuracy: location.horizontalAccuracy, date: date, elapsed: elapsed, speed: speed,
            segment: segment, phase: phase, cumulativeDistanceMeters: total,
            verticalAccuracy: altitude == nil ? nil : location.verticalAccuracy)
        let split = (run?.splits.count ?? 0) + 1
        if total >= Double(split) * 1000 && total > before {
            let prior = run?.points.last?.elapsed ?? elapsed
            let at = prior + (elapsed - prior) * (Double(split) * 1000 - before) / (total - before)
            let previous = run?.splits.reduce(0.0) { $0 + $1.seconds } ?? 0
            run?.splits.append(.init(id: split, seconds: max(0, at - previous)))
        }
        elevation.accept(point)
        run?.elevation = elevation.totals
        run?.points.append(point)
    }
}

extension OfflineRun: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in for location in locations { self.fix(location) } }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            guard self.run?.plan.outdoor == true, self.run?.clock.current == nil,
                  !self.saving, !self.interrupted else { return }
            self.gap()
        }
    }
}

extension OfflineRun: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let identity = ObjectIdentifier(player)
        Task { @MainActor in if self.player.map(ObjectIdentifier.init) == identity { self.releaseAudio() } }
    }
}

extension OfflineRun: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.sync() }
    }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.sync() }
    }
    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard file.metadata?["kind"] as? String == "plan",
              let data = try? Data(contentsOf: file.fileURL), data.count < 5_000_000 else { return }
        Task { @MainActor in self.receive(data) }
    }
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        if let id = userInfo["accepted"] as? String { Task { @MainActor in self.acknowledge(id) } }
    }
}
