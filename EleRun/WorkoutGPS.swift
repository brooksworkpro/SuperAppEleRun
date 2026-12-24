import CoreLocation
import Foundation
import Observation

/// iOS 17 only has the old name, which the current SDK marks as deprecated everywhere.
private protocol StationaryBeforeiOS18 { var isStationary: Bool { get } }
extension CLLocationUpdate: StationaryBeforeiOS18 {}

@MainActor @Observable
final class WorkoutGPS {
    var status = "GPS starts with your outdoor workout"
    var hasFix = false
    var needsLocationSettings = false
    var hasPreciseLocation = true
    var failed = false
    private var accuracyMeters: Double?
    func status(units: RunUnits) -> String {
        guard hasFix, let accuracyMeters else { return status }
        return "GPS recording · accuracy ±\(units.elevation(accuracyMeters))"
    }
    var onLocation: ((CLLocation) -> Void)?
    var onGap: (() -> Void)?
    /// The phone is still: iOS may send nothing until it moves again. That silence isn't lost GPS.
    var onStandstill: (() -> Void)?
    private let manager = CLLocationManager()
    private var task: Task<Void, Never>?
    private var background: CLBackgroundActivitySession?
    private var service: Any?

    var denied: Bool { manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted }

    /// GPS that had no permission can start once the person allows it in Settings.
    static func canStart(afterRefusal refused: Bool, now status: CLAuthorizationStatus) -> Bool {
        refused && status != .denied && status != .restricted
    }

    /// Called every second of an outdoor workout, so coming back from Settings is enough.
    func startIfAllowedNow() {
        guard Self.canStart(afterRefusal: needsLocationSettings, now: manager.authorizationStatus) else { return }
        stop()
        start()
    }

    func start(recordInBackground: Bool = true) {
        guard task == nil else { return }
        failed = false
        needsLocationSettings = denied || !CLLocationManager.locationServicesEnabled()
        hasPreciseLocation = manager.authorizationStatus == .notDetermined || manager.accuracyAuthorization == .fullAccuracy
        guard !needsLocationSettings else {
            status = "Location unavailable · timer continues, add distance later"
            return
        }
        status = "Finding an accurate GPS signal…"
        if #available(iOS 18, *) {
            service = CLServiceSession(authorization: .whenInUse)
        } else if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        if recordInBackground { background = CLBackgroundActivitySession() }
        task = Task { [weak self] in
            do {
                for try await update in CLLocationUpdate.liveUpdates(.fitness) {
                    guard !Task.isCancelled, let self else { break }
                    self.hasPreciseLocation = self.manager.accuracyAuthorization == .fullAccuracy
                    if #available(iOS 18, *) {
                        if update.authorizationDenied || update.authorizationRestricted || update.authorizationDeniedGlobally {
                            self.needsLocationSettings = true
                            self.status = "Location unavailable · timer continues, add distance later"
                            self.hasFix = false
                            self.onGap?()
                            continue
                        }
                    }
                    let still = if #available(iOS 18, *) { update.stationary } else { (update as any StationaryBeforeiOS18).isStationary }
                    guard let location = update.location,
                          location.horizontalAccuracy >= 0, location.horizontalAccuracy <= 35,
                          abs(location.timestamp.timeIntervalSinceNow) <= 10 else {
                        if still, let onStandstill = self.onStandstill { onStandstill(); continue }
                        self.hasFix = false
                        self.status = self.hasPreciseLocation ? "Weak GPS · distance may be incomplete; timer continues"
                            : "Precise Location is off · timer continues, add distance later"
                        self.onGap?()
                        continue
                    }
                    self.hasFix = true
                    self.accuracyMeters = location.horizontalAccuracy
                    self.status = "GPS recording"
                    self.onLocation?(location)
                    if still { self.onStandstill?() }
                }
            } catch {
                guard !Task.isCancelled else { return }
                self?.failed = true
                self?.hasFix = false
                self?.status = "GPS interrupted · timer continues, add or correct distance later"
                self?.onGap?()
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
        hasFix = false
        accuracyMeters = nil
    }
}

@MainActor
struct RouteRecorder {
    var capture: WorkoutCapture
    var anchor: CLLocation?
    var segment = 0
    var isGap = false
    private var signal = RouteSignal()
    /// iOS went quiet because the phone was still.
    private var still = false
    private var elevation: RouteElevationTracker
    var lastSplitElapsed: Double = 0
    var speed: Double?

    init(capture: WorkoutCapture) {
        self.capture = capture
        let existing = WorkoutElevation(capture: capture)
        elevation = RouteElevationTracker(totals: capture.elevationTotals ?? RecordedElevation(
            ascentMeters: existing.ascent ?? 0, descentMeters: existing.descent ?? 0,
            observedDistanceMeters: existing.coveredDistanceMeters))
        if capture.points.isEmpty && capture.elevationTotals == nil {
            elevation = RouteElevationTracker()
        }
        if elevation.totals.descentMeters == nil { elevation.totals.descentMeters = 0 }
        segment = (capture.points.last?.segment ?? -1) + 1
        lastSplitElapsed = capture.splits.reduce(0) { $0 + $1.seconds }
    }

    mutating func gap(qualityIssue: Bool = true) {
        if !isGap {
            if qualityIssue && capture.mode == .outdoor { capture.gaps += 1 }
            segment += 1
        }
        isGap = true
        still = false
        signal.reset()
        anchor = nil
        speed = nil
        elevation.gap()
        storeElevation()
    }

    /// The next fix may come much later. It starts a new stretch, without counting as lost GPS.
    mutating func standstill() { still = anchor != nil }

    mutating func finishElevation() {
        elevation.gap()
        storeElevation()
    }

    private mutating func storeElevation() {
        capture.elevationTotals = elevation.totals
        capture.ascentMeters = elevation.totals.ascentMeters
    }

    mutating func accept(_ location: CLLocation, elapsed: Double, phase: String) {
        guard capture.points.count < 14_400 else { gap(); return }
        let freshSpeed = location.speed >= 0 && location.speedAccuracy >= 0 && location.speedAccuracy <= 1.5 ? location.speed : nil
        speed = freshSpeed
        let altitude = location.altitude.isFinite && location.verticalAccuracy >= 0 && location.verticalAccuracy <= 10
            ? location.altitude : nil
        if let anchor {
            switch signal.check(location, from: anchor) {
            case .older: return
            case .lost: gap(qualityIssue: !still); accept(location, elapsed: elapsed, phase: phase); return
            case .jumped: gap(); return
            case .follows: still = false
            }
            guard (freshSpeed ?? 0) < 8 else { gap(); return }
            let meters = location.distance(from: anchor)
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
        }
        self.anchor = location
        isGap = false
        let point = RoutePoint(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
            altitude: altitude, accuracy: location.horizontalAccuracy, date: location.timestamp, elapsed: elapsed,
            speed: freshSpeed, segment: segment, phase: phase, cumulativeDistanceMeters: capture.distanceMeters,
            verticalAccuracy: altitude == nil ? nil : location.verticalAccuracy)
        capture.points.append(point)
        elevation.accept(point)
        capture.elevationTotals = elevation.totals
        // Keep the old field in step for older readers and existing exports.
        capture.ascentMeters = elevation.totals.ascentMeters
    }
}
