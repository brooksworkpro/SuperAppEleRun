# Journal, workout files and workout recovery storage

Application Support `EleRun/` holds:
- `health-journal-v1.json`: the journal (`SavedState`, same path and schema version 1, without `activeSession`).
- `workouts/<workout UUID>`: one workout file per saved workout with route points or heart rate readings.
- `active-session.json`: the workout in progress.
- `Safety copies/`: copies kept before a restore, and before the one-time move to workout files.

## Journal and workout files (Task 4, December 2026)

- The journal keeps each workout's summary and `WorkoutCapture.series` (`WorkoutSeriesInfo`):
  - `format` and the `points`/`heartRates` counts;
  - the heart rate summary (average, maximum, readings, full coverage);
  - `elevation` (what the plan and hill effort use) and `displayElevation` (only when it differs);
  - imperial `mileSplits`, interval paces (`RouteIntervalPaces`);
  - a ~120-point route `outline` for Today/history thumbnails (`RouteOutline`: 1e-5° zigzag-varint deltas, base64).
- While `series` is set, the journal's `points` and `heartRate` are empty. Summaries are computed from the capture as recorded, before rounding, so lists, plan, awards and the displayed numbers stay exactly as they were.
- Readers use those summaries: `WorkoutElevation`, `WorkoutHeartRate`, `displaySplits`, `RouteIntervalPaces(capture:)`, `TodayRoutePathCache`, `routePointCount`. Plan, awards, Today and Progress never open a workout file.
- Only the workout summary screen opens a file, through `store.fullCapture(of:)`. It is used for the route map, speed/interval map, elevation chart and splits card. `recordWithSeries` does the same for Apple Health export. A small LRU cache keeps the last 6 opened. An unreadable file shows the journal's summary instead and is logged once.
- Workout file format (`WorkoutSeries`, format 1):
  - Envelope `CompressedBlob`: magic `ELWS`, UInt16 version, method (0 raw, 1 LZFSE from Apple's Compression framework), reserved byte, UInt32 payload length and CRC-32, all little-endian.
  - Payload: point count, phase-name table, one flags byte per point (altitude, speed, cumulative distance and vertical accuracy present or not), then zigzag-varint delta columns for date, elapsed, latitude, longitude, accuracy, segment, phase, altitude, speed, distance and vertical accuracy; then heart rate dates and bpm.
  - Precision (`SeriesPrecision`): latitude/longitude 1e-5°, altitude 0.1 m, date/elapsed 0.1 s, speed 0.1 m/s, cumulative distance 0.1 m, horizontal accuracy 1 m, vertical accuracy 0.1 m (read by `RoutePoint.location` and elevation), bpm whole numbers. Points are never thinned.
  - A newer format is refused with "made by a newer version of EleRun".
- Heart rate merging dedupes Health samples against saved readings at 0.1 s keys. The Health route export accepts point times up to 0.05 s outside the workout and places them at its edge.
- Saving is off the main thread (`JournalDisk`, one serial queue):
  - `commit` normalizes, moves new points/readings into pending workout files, checks that changed items encode (so non-finite values are still refused at commit), updates `state` and starts a background write.
  - Changes made during a write are coalesced. Each job writes workout files first, then the journal, then removes deleted workouts' files.
  - A recovery file is removed only after the save containing the finished workout lands.
  - A failure reports once ("Your latest changes couldn’t be saved yet. EleRun will keep trying."), retries after 5 s and on returning to the foreground.
  - Going to the background asks iOS for time to finish (`BackgroundSaveTask`).
  - Export, restore and erase wait for saving first (`waitUntilSaved`).
- Workout checkpoints are written on the same queue:
  - `checkpointSession` updates `state.activeSession` on the main thread (a copy, under 1 ms however long the workout) and queues the JSON encode and write.
  - Save clock changes and pause boundaries in the same checkpoint. On iPhone relaunch, keep the original pause start, merge duplicate open pauses from older checkpoints and use any saved resume time to close the previous pause. The recovered session waits for explicit Resume.
  - Only one checkpoint write runs at a time. Checkpoints made during a write wait, and a newer one replaces an older one, so only the latest is written next.
  - A failed write sets the same error message, and `WorkoutRuntime.checkpointNotWritten` shows the checkpoint status and checkpoints again on its next update. A disk error no longer blocks pausing or coaching changes in memory; the next write retries.
  - Order on the queue is kept: removing the recovery file (finish, restore, start of a new workout) is queued after any checkpoint already being written and drops one still waiting. Discard waits for writes already queued (`runNow`), so it still reports a failed removal and keeps the workout visible.
  - `waitUntilSaved` and the background task also wait for a checkpoint being written.
  - Measured in the Simulator: 0.1–0.6 ms on the main thread per checkpoint; the write took 1–9 ms off the main thread for a short workout.
- A saved workout's file is rewritten only when its points or readings change, after reading the current file; an unreadable one is never overwritten. A check-in, setting or other workout edit rewrites only the journal. New heart rate readings update only the heart rate summary; route summaries stay as recorded.

## One-time move from the old format (first launch after the update)

- Runs at launch if any workout still has points or readings inside the journal:
  1. Each series is rounded, encoded and decoded again, and must match: same counts, cumulative distances within 0.05 m.
  2. Summaries are filled in from the recorded points, including elevation totals for older workouts.
  3. Every workout's hill load and `TrainingEngine.plan` (kinds nil/walkRun/walk, midday of each of the past 30 days) must be identical from the new journal.
  4. Files are written and read back, the old journal is copied to `Safety copies/journal-before-workout-files.json`, and only then is the journal rewritten.
- Any failure keeps the old format for that launch (new workouts stay inline too) and retries next launch.
- The next launch that opens the new journal deletes that safety copy.
- At each launch, files whose workout has no `series` and no inline data are relinked (covers an older build saving the journal without links), and files no workout uses are removed.
- Measured in the Simulator: a 56 MB journal (180 routes × 1,000 points plus 12 indoor) becomes a 605 KB journal plus 611 KB of workout files in about 3 s.
- Older routes without cumulative distances measure coverage and mile splits with `CLLocation.distance`. Its results vary by millimetres depending on what it measured just before, so those two values were never exactly repeatable. The saved summary is one such value. `WorkoutStorageRegressionChecks` allows 0.1 m and 0.05 s there and is exact elsewhere.

## Unchanged rules

- Every write is an atomic replacement with completeFileProtectionUntilFirstUserAuthentication.
- An unreadable main journal stays preserved and blocks saving and export; only Restore from file may replace it, after keeping its bytes in a safety copy.
- An unreadable sidecar is renamed to `active-session-unreadable-<date>.json`, retained and reported without blocking journal saves or export. If renaming fails, preserve the original, skip deletion and retry the rename before any new checkpoint write.
- New samples require neither original file to exist.
- `active-session.json` directly encodes `ActiveSession` (points inline while recording), in the same JSON as before, so launch recovery reads old and new checkpoints alike. Ten-second/forced runtime checkpoints and session pause/coaching/auto-pause changes write only this file, off the main thread; they never rewrite saved workouts. A move out of a legacy journal still writes it before returning, before the journal copy is removed.
- Launch accepts a legacy journal activeSession and the sidecar, ignores session IDs present in saved workouts, and uses the newest checkpoint if both remain. Restore paused at the last checkpoint; never infer unobserved elapsed movement. Migration writes recovery before stripping its legacy journal copy.
- Finishing saves the workout first, then removes recovery; if cleanup fails, the saved ID prevents stale restoration. Discard reports failure and stays visible if the recovery file cannot be removed. It clears any legacy journal copy before deleting recovery.
- RoutePoint identity is computed from its timestamp, never encoded. Unknown legacy UUID keys still decode. Elevation chart identity uses the same timestamp.
- There is no cloud sync. Backup files, Restore from file (with its safety copy), Erase all data and the one-time removal of the old cloud account's leftovers: `data.md`.
- `WorkoutStorageRegressionChecks` (in `EleRunTests`, in memory) covers the migration, plan parity, sizes, file and archive round trips, damaged/newer files and heart rate dedupe on a generated year.

## Workout and mountain choices

- The optional RunnerPreferences.mountainID is resolved against the existing vault each time. Missing, locked and unknown choices display Ember Peaks. WorkoutOptions.focus defaults to adaptive on absent or unknown values. A live focus change checkpoints the active session only. No storage migration is needed.
- RouteGhost uses the existing full capture opened by the workout summary. Never persist a second route, an identifier for a comparison, or a time gap. A relaunched session resumes without Ghost. TrainingWindows reads summaries only.
