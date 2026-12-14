#if DEBUG
import CoreLocation
import Foundation

/// Pure in-memory regression checks for workout files. No journal on disk, preferences,
/// permissions or sensors: a year of generated workouts goes through the same migration,
/// summaries, file format and backup archive code the app uses.
@MainActor
enum WorkoutStorageRegressionChecks {
    static func run() {
        let legacy = year()
        let pointCount = legacy.workouts.reduce(0) { $0 + ($1.capture?.points.count ?? 0) }
        let routes = legacy.workouts.filter { $0.capture?.mode == .outdoor }
        precondition(routes.count == 180 && routes.allSatisfy { $0.capture?.points.count == 1000 }, "180 routes of 1,000 points")
        guard let (migrated, files) = try? EleRunStore.movedToWorkoutFiles(legacy) else {
            preconditionFailure("Migration must succeed, including plan parity for 30 days")
        }
        precondition(EleRunStore.sameTraining(legacy, migrated), "Plan for the past 30 days must not change")
        let decoded = Dictionary(uniqueKeysWithValues: files.map { ($0.id, $0.series) })
        var bandChanges = 0, bands = 0
        for (before, after) in zip(legacy.workouts, migrated.workouts) {
            precondition(before.id == after.id && before.date == after.date && before.seconds == after.seconds)
            precondition(before.completedDistanceKM == after.completedDistanceKM, "Distance")
            precondition(before.terrainEffortKM == after.terrainEffortKM && before.terrainLoadKM == after.terrainLoadKM, "Hill load")
            guard let recorded = before.capture, let saved = after.capture else { continue }
            precondition(saved.points.isEmpty && saved.heartRate.isEmpty, "The journal must not keep points or readings")
            precondition(saved.splits == recorded.splits && saved.pauses == recorded.pauses)
            // Older routes without cumulative distances measure miles with CLLocation too: allow
            // the few milliseconds its varying results can move a mile boundary.
            for units in [RunUnits.metric, .imperial] {
                let old = recorded.displaySplits(units: units), new = saved.displaySplits(units: units)
                precondition(old.count == new.count && zip(old, new).allSatisfy { $0.id == $1.id && abs($0.seconds - $1.seconds) <= 0.05 }, "Splits")
            }
            for display in [false, true] {
                let old = WorkoutElevation(capture: recorded, forDisplay: display)
                let new = WorkoutElevation(capture: saved, forDisplay: display)
                // Older routes without cumulative distances measure coverage with CLLocation, whose
                // results differ by millimetres depending on what it measured just before.
                precondition(old.ascent == new.ascent && old.descent == new.descent
                             && abs(old.coveredDistanceMeters - new.coveredDistanceMeters) <= 0.1, "Elevation")
            }
            let oldHeart = WorkoutHeartRate(capture: recorded), newHeart = WorkoutHeartRate(capture: saved)
            precondition(oldHeart.average == newHeart.average && oldHeart.maximum == newHeart.maximum
                         && oldHeart.count == newHeart.count && oldHeart.hasFullCoverage == newHeart.hasFullCoverage, "Heart rate")
            precondition(RouteIntervalPaces(capture: recorded) == RouteIntervalPaces(capture: saved), "Interval paces")
            precondition(RouteOutline(points: recorded.points) == saved.series?.outline, "Thumbnail outline")
            guard let series = decoded[after.id] else {
                precondition(!recorded.hasInlineSeries)
                continue
            }
            precondition(series.points.count == recorded.points.count && series.heartRate.count == recorded.heartRate.count)
            precondition(series.points.map(\.segment) == recorded.points.map(\.segment)
                         && series.points.map(\.phase) == recorded.points.map(\.phase), "Segments and phases")
            for (file, point) in zip(series.points, recorded.points) {
                precondition(abs(file.latitude - point.latitude) <= 0.5e-5 + 1e-12
                             && abs(file.longitude - point.longitude) <= 0.5e-5 + 1e-12
                             && abs(file.elapsed - point.elapsed) <= 0.05 + 1e-9
                             && abs(file.date.timeIntervalSince(point.date)) <= 0.05 + 1e-6, "Point precision")
            }
            // Recorded speed bands on the pace map, from file speeds (0.1 m/s) vs recorded ones.
            let oldMap = RouteSpeedAnalysis(points: recorded.points).segments
            let newMap = RouteSpeedAnalysis(points: series.points).segments
            bands += oldMap.count
            if oldMap.map(\.band) != newMap.map(\.band) || oldMap.map(\.coordinates.count) != newMap.map(\.coordinates.count) {
                bandChanges += 1
            }
            let intervalsOld = RouteSpeedAnalysis(points: recorded.points, paceMode: false).segments
            let intervalsNew = RouteSpeedAnalysis(points: series.points, paceMode: false).segments
            precondition(intervalsOld.map(\.kind) == intervalsNew.map(\.kind)
                         && intervalsOld.map(\.coordinates.count) == intervalsNew.map(\.coordinates.count), "Interval map")
        }
        let journal = (try? JSONEncoder().encode(migrated))?.count ?? .max
        let legacySize = (try? JSONEncoder().encode(legacy))?.count ?? 0
        let fileBytes = files.reduce(0) { $0 + $1.data.count }
        precondition(journal < 1_000_000, "Journal \(journal) bytes")
        precondition(fileBytes < 5_000_000, "Workout files \(fileBytes) bytes")
        checkArchive(migrated, files: files, legacy: legacy)
        checkDamage(files[0].data)
        checkHeartRateMerge(migrated, decoded)
        NSLog("Workout storage checks passed: %d workouts, %d points; journal %d bytes (was %d), workout files %d bytes; pace map bands changed in %d of %d workouts (%d segments)",
              legacy.workouts.count, pointCount, journal, legacySize, fileBytes, bandChanges, files.count, bands)
    }

    private static func checkArchive(_ migrated: SavedState, files: [EleRunStore.MovedSeries], legacy: SavedState) {
        let workoutFiles = Dictionary(uniqueKeysWithValues: files.map { ($0.id, $0.data) })
        guard let archive = try? BackupArchive.data(journal: migrated, workoutFiles: workoutFiles),
              let restored = try? BackupArchive.read(archive) else { preconditionFailure("Archive round trip") }
        precondition(restored.state == migrated && restored.workoutFiles == workoutFiles, "Archive round trip")
        // An EleRun 1.1 .json backup still opens, with its points and readings inside.
        guard let json = try? JSONEncoder().encode(legacy), let old = try? JournalFile.read(json) else {
            preconditionFailure("Old .json backup")
        }
        precondition(old == legacy, "Old .json backup")
        var damaged = archive
        damaged[damaged.count / 2] ^= 0xFF
        precondition((try? BackupArchive.read(damaged)) == nil, "A damaged archive must be refused")
        precondition((try? BackupArchive.read(archive.prefix(archive.count - 9))) == nil, "A cut-off archive must be refused")
    }

    private static func checkDamage(_ file: Data) {
        var damaged = file
        damaged[damaged.count - 3] ^= 0x10
        precondition((try? WorkoutSeries(fileData: damaged)) == nil, "A damaged workout file must be refused")
        var newer = file
        newer[4] = 2
        do {
            _ = try WorkoutSeries(fileData: newer)
            preconditionFailure("A newer workout file must be refused")
        } catch WorkoutSeriesError.newerFormat {
        } catch { preconditionFailure("A newer workout file must say so") }
        precondition((try? WorkoutSeries(fileData: Data())) == nil)
    }

    /// Readings already in a workout file match Health samples at 0.1 s: no duplicates.
    private static func checkHeartRateMerge(_ migrated: SavedState, _ decoded: [UUID: WorkoutSeries]) {
        guard let workout = migrated.workouts.first(where: { (decoded[$0.id]?.heartRate.count ?? 0) > 10 }),
              var capture = workout.capture, let series = decoded[workout.id] else { preconditionFailure("No heart rate") }
        capture.points = series.points
        capture.heartRate = series.heartRate
        let again = series.heartRate.map { HealthReading(id: UUID(), value: $0.bpm, date: $0.date.addingTimeInterval(0.03), source: "Apple Watch") }
        let merged = WorkoutHeartRate.merging(again, into: capture)
        precondition(merged.heartRate == capture.heartRate, "Saved readings must not be added twice")
    }

    // MARK: A year of workouts

    /// A year: 180 outdoor workouts of 1,000 route points each, plus 12 indoor ones, all with
    /// heart rate every 5 s. Older ones mimic earlier journals: no cumulative distance or
    /// elevation totals.
    static func year(now: Date = .now) -> SavedState {
        var random = Generator(seed: 42)
        var profile = RunnerProfile.sample
        profile.name = "Sam"
        profile.runDays = [2, 4, 6]
        profile.sessionMinutes = 25
        profile.ageSetAt = now.addingTimeInterval(-400 * 86_400)
        var state = SavedState(profile: profile)
        state.preferences = RunnerPreferences()
        let calendar = Calendar.current
        for week in 0..<52 {
            let date = now.addingTimeInterval(-Double(52 - week) * 7 * 86_400)
            state.checkIns.append(WeeklyCheckIn(date: date, energy: 3 + Int(random.next() * 2), recovery: "Good",
                restingHR: 60 + Int(random.next() * 5), warningSymptoms: false, note: ""))
        }
        for index in 0..<192 {
            let daysAgo = index < 180 ? Double(179 - index) * 2 : Double(index - 180) * 30 + 1
            let day = calendar.startOfDay(for: now.addingTimeInterval(-daysAgo * 86_400))
            let start = day.addingTimeInterval(7 * 3600 + random.next() * 3600)
            guard start < now else { continue }
            let kind: WorkoutKind = index % 6 == 5 ? .walk : .walkRun
            let plan = TrainingEngine.plan(state: state, at: start, kind: kind)
            var record = workout(index: index, start: start, plan: plan, random: &random)
            record.training = TrainingFeedback(stage: plan.stage, plannedSeconds: plan.totalSeconds,
                feeling: WorkoutFeeling(rawValue: 2 + index % 3), plan: plan)
            state.workouts.append(record)
        }
        state.workouts.sort { $0.date < $1.date }
        return state
    }

    private static func workout(index: Int, start: Date, plan: TrainingPlan, random: inout Generator) -> WorkoutRecord {
        let outdoor = index < 180
        let legacy = index < 90 && index % 3 == 0
        let total = plan.totalSeconds
        var capture = WorkoutCapture(mode: outdoor ? .outdoor : .indoor, startedAt: start)
        var recorder = RouteRecorder(capture: capture)
        let center = CLLocationCoordinate2D(latitude: 40.70 + Double(index % 5) * 0.01, longitude: -74.00 - Double(index % 4) * 0.01)
        let radius = 350.0 + Double(index % 7) * 40
        var angle = random.next() * 2 * .pi
        let step = total / 1000
        var wall = start
        var elapsed = 0.0
        let pauseAt = index % 5 == 1 ? total * 0.4 : .infinity
        let gapAt = index % 4 == 2 ? total * 0.6 : .infinity
        // Fixes 2.3 m or more apart, so the recorder keeps every one: 1,000 points per route.
        while outdoor ? recorder.capture.points.count < 1000 : elapsed < total {
            if elapsed >= pauseAt && capture.pauses.isEmpty {
                capture.pauses.append(WorkoutPause(start: wall, end: wall.addingTimeInterval(45)))
                wall = wall.addingTimeInterval(45)
            }
            if elapsed >= gapAt && wall.timeIntervalSince(start) < elapsed + 30 { wall = wall.addingTimeInterval(25) }
            let phase = phaseTitle(plan.phases, at: elapsed)
            let speed = phase == "Easy jog" ? 2.6 + random.next() * 0.4 : 1.35 + random.next() * 0.3
            angle += max(speed * step, 2.3) / radius
            let noise = (random.next() - 0.5) * 0.4
            let coordinate = CLLocationCoordinate2D(
                latitude: center.latitude + (radius + noise) * cos(angle) / 111_000,
                longitude: center.longitude + (radius + noise) * sin(angle) / (111_000 * cos(center.latitude * .pi / 180)))
            let altitude = 40 + 12 * sin(angle * 2) + (random.next() - 0.5) * 0.6
            let location = CLLocation(coordinate: coordinate, altitude: altitude, horizontalAccuracy: 3 + random.next() * 3,
                verticalAccuracy: 3 + random.next() * 4, course: 0, courseAccuracy: 1, speed: speed,
                speedAccuracy: 0.4 + random.next() * 0.5, timestamp: wall)
            if outdoor { recorder.accept(location, elapsed: elapsed, phase: phase) }
            elapsed += step
            wall = wall.addingTimeInterval(step)
        }
        if outdoor {
            recorder.finishElevation()
            let pauses = capture.pauses
            capture = recorder.capture
            capture.pauses = pauses
        }
        capture.startedAt = start
        capture.finishedAt = wall
        capture.recordedSeconds = max(total, elapsed)
        var reading = start
        while reading < wall {
            let jog = phaseTitle(plan.phases, at: reading.timeIntervalSince(start)) == "Easy jog"
            let bpm = (jog ? 138.0 : 112.0) + (random.next() * 12).rounded() + (index % 4 == 0 ? 0.4 : 0)
            capture.heartRate.append(HeartReading(date: reading.addingTimeInterval(random.next() * 0.9), bpm: bpm))
            reading = reading.addingTimeInterval(5)
        }
        capture.heartRateSource = "Apple Watch"
        if legacy {
            // Journals from before cumulative distance and elevation totals.
            capture.points = capture.points.map { point in
                var old = point
                old.cumulativeDistanceMeters = nil
                old.verticalAccuracy = nil
                return old
            }
            capture.elevationTotals = nil
        } else if index % 7 == 0, var totals = capture.elevationTotals {
            // An old loop saved with gain but no loss, repaired for display only.
            totals.descentMeters = 0
            capture.elevationTotals = totals
        }
        var record = WorkoutRecord(date: start, title: plan.title, seconds: max(total, elapsed),
            distanceKM: capture.recordedDistanceKM, effort: index % 9 == 0 ? .vigorous : .moderate, capture: capture)
        record.endedAt = wall
        if index % 11 == 4, let km = record.distanceKM {
            record.distanceKM = km * 1.2
            record.distanceWasEdited = true
        }
        return record
    }

    private static func phaseTitle(_ phases: [WorkoutPhase], at elapsed: Double) -> String {
        var remaining = elapsed
        for phase in phases {
            if remaining < phase.seconds { return phase.title }
            remaining -= phase.seconds
        }
        return phases.last?.title ?? "Walk"
    }

    /// Deterministic, so every run checks the same year.
    private struct Generator {
        var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(1 << 53)
        }
    }
}
#endif
