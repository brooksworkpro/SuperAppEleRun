import CoreLocation
import CoreMotion
import Foundation
import Observation

@MainActor @Observable
final class WorkoutGPS {
    var status = "GPS starts with your outdoor workout"
    var hasFix = false
    var motionStatus = "Motion is used only for optional auto-pause"
    var stationary = false
    var moving = false
    var motionDate: Date?
    var onLocation: ((CLLocation) -> Void)?
    var onGap: (() -> Void)?
    private let manager = CLLocationManager()
    private let motion = CMMotionActivityManager()
    private var task: Task<Void, Never>?
    private var background: CLBackgroundActivitySession?
    private var service: Any?

    var denied: Bool { manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted }
    var motionAllowed: Bool { CMMotionActivityManager.authorizationStatus() == .authorized }

    func start(autoPause: Bool) {
        guard task == nil else { return }
        guard !denied, CLLocationManager.locationServicesEnabled() else {
            status = "Location unavailable · timer continues, add distance later"
            return
        }
        status = "Finding an accurate GPS signal…"
        if #available(iOS 18, *) {
            service = CLServiceSession(authorization: .whenInUse)
        } else if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        background = CLBackgroundActivitySession()
        if autoPause { startMotion() }
        task = Task { [weak self] in
            do {
                for try await update in CLLocationUpdate.liveUpdates(.fitness) {
                    guard !Task.isCancelled, let self else { break }
                    if #available(iOS 18, *) {
                        if update.authorizationDenied || update.authorizationRestricted || update.authorizationDeniedGlobally {
                            self.status = "Location unavailable · timer continues, add distance later"
                            self.hasFix = false
                            self.onGap?()
                            continue
                        }
                    }
                    guard let location = update.location,
                          location.horizontalAccuracy >= 0, location.horizontalAccuracy <= 35,
                          abs(location.timestamp.timeIntervalSinceNow) <= 10 else {
                        self.hasFix = false
                        self.status = "Weak GPS · distance may be incomplete; timer continues"
                        self.onGap?()
                        continue
                    }
                    self.hasFix = true
                    self.status = "GPS recording · accuracy ±\(Int(location.horizontalAccuracy)) m"
                    self.onLocation?(location)
                }
            } catch {
                self?.hasFix = false
                self?.status = "GPS interrupted · timer continues, add or correct distance later"
                self?.onGap?()
            }
        }
    }

    private func startMotion() {
        guard CMMotionActivityManager.isActivityAvailable() else {
            motionStatus = "Auto-pause unavailable on this device · pause manually"
            return
        }
        guard CMMotionActivityManager.authorizationStatus() != .denied else {
            motionStatus = "Motion access is off · pause manually"
            return
        }
        motion.startActivityUpdates(to: .main) { [weak self] activity in
            guard let activity else { return }
            let still = activity.stationary && activity.confidence != .low
            let onFoot = (activity.walking || activity.running) && activity.confidence != .low
            Task { @MainActor in
                self?.stationary = still
                self?.moving = onFoot
                self?.motionDate = .now
                self?.motionStatus = "Motion-assisted auto-pause · slow walking still counts"
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        background?.invalidate()
        background = nil
        if #available(iOS 18, *), let session = service as? CLServiceSession { session.invalidate() }
        service = nil
        motion.stopActivityUpdates()
        hasFix = false
        stationary = false
        moving = false
        motionDate = nil
    }
}

@MainActor
struct RouteRecorder {
    var capture: WorkoutCapture
    var anchor: CLLocation?
    var segment = 0
    var isGap = false
    var lastAltitude: Double?
    var lastSplitElapsed: Double = 0
    var speed: Double?

    init(capture: WorkoutCapture) {
        self.capture = capture
        segment = (capture.points.last?.segment ?? -1) + 1
        lastSplitElapsed = capture.splits.reduce(0) { $0 + $1.seconds }
    }

    mutating func gap() {
        if !isGap { capture.gaps += 1; segment += 1 }
        isGap = true
        anchor = nil
        speed = nil
        lastAltitude = nil
    }

    mutating func accept(_ location: CLLocation, elapsed: Double, phase: String) {
        guard capture.points.count < 14_400 else { gap(); return }
        let freshSpeed = location.speed >= 0 && location.speedAccuracy >= 0 && location.speedAccuracy <= 1.5 ? location.speed : nil
        speed = freshSpeed
        let altitude = location.verticalAccuracy >= 0 && location.verticalAccuracy <= 10 ? location.altitude : nil
        if let anchor {
            let seconds = location.timestamp.timeIntervalSince(anchor.timestamp)
            guard seconds > 0 else { return }
            guard seconds <= 15 else { gap(); accept(location, elapsed: elapsed, phase: phase); return }
            let meters = location.distance(from: anchor)
            guard meters / seconds < 8, (freshSpeed ?? 0) < 8 else { gap(); return }
            // Avoid accumulating stationary GPS drift; retain the anchor until measurable displacement.
            let floor = max(2, (anchor.horizontalAccuracy + location.horizontalAccuracy) * 0.15)
            if meters < floor { return }
            let before = capture.distanceMeters
            capture.distanceMeters += meters
            let nextKM = (capture.splits.count + 1) * 1000
            if before < Double(nextKM), capture.distanceMeters >= Double(nextKM) {
                let fraction = (Double(nextKM) - before) / max(1, meters)
                let priorElapsed = capture.points.last?.elapsed ?? elapsed
                let splitElapsed = priorElapsed + (elapsed - priorElapsed) * fraction
                capture.splits.append(.init(id: nextKM / 1000, seconds: max(0, splitElapsed - lastSplitElapsed)))
                lastSplitElapsed = splitElapsed
            }
            if let altitude, let previous = lastAltitude, altitude - previous >= 3 {
                capture.ascentMeters += altitude - previous
                lastAltitude = altitude
            } else if let altitude, lastAltitude == nil || altitude < (lastAltitude ?? altitude) - 3 {
                lastAltitude = altitude
            }
        } else {
            lastAltitude = altitude
        }
        self.anchor = location
        isGap = false
        capture.points.append(.init(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
            altitude: altitude, accuracy: location.horizontalAccuracy, date: location.timestamp, elapsed: elapsed,
            speed: freshSpeed, segment: segment, phase: phase))
    }
}
