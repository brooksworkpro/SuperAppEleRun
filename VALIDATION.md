# EleRun · Elevate Your Run

## Release checks for 1.2.0 (27)

Record the build shown in TestFlight for each pass. Results from build 26 are a useful baseline. Repeat the checks below on the new candidate before treating these changes as verified. A compiler check or a rendered preview cannot validate the paired devices.

### Before the beta

- [ ] Double-click `Test-EleRun.command` in this checkout. Review the number of tests run, failures, and skipped tests. If CoreSimulator is unavailable, restore the Xcode simulator service and rerun. Leave previous results intact.
- [ ] Use `scripts/testflight.sh --no-upload` to run the tests, build the signed archive and verify the export. Confirm the embedded Watch and widget use the same version and build as the phone, and that the Watch includes the offline cues.
- [ ] After a successful preflight, use `scripts/testflight.sh` for the authorized upload. Check the processing result and install the same build on iPhone and Watch. Never count a local executable as a TestFlight install.

### 1. Protect the run

- [ ] Back up test history under You → Data. With disposable test data on a spare installation, restore the backup and compare workout count, dates, routes, heart rate graphs, units, progress and reminders. Never erase a live profile for this test.
- [ ] Start outdoors on iPhone. Lock the phone, walk a measured route, stop, move, manually pause and resume. Check elapsed time, distance, route gaps and one saved workout. Check that a manual pause stays paused until resumed.
- [ ] During a short test workout interrupt audio, disconnect and reconnect AirPods 3, then listen to the next transition. Check for overlapping voices, late cues, music volume returning and unexpected speaker playback. Use Watch to check the heart rate display.
- [ ] Check an interrupted workout and a cancelled workout separately. Confirm recovery or a clear save/discard choice. A discarded session should grant no distance, training credit, XP or medals.
- [ ] Record start and end battery levels, duration, GPS mode and audio for the same route as build 26. Repeat on an older supported iPhone if available. Review launch and scroll behavior with a long workout history.

### 2. The premium experience

- [ ] On Today, check the mountain and trail before starting, mid-session and after saving. Confirm the time of day and seasonal details. Repeat with Reduce Motion, VoiceOver, large text and Low Power Mode. Confirm there is a readable static version.
- [ ] Save a planned session and review the finish, one relevant coach note, rewards and next workout. Check the first mile or jog with disposable history. Try a previous route with Ghost. The cue should refer to the correct prior workout.
- [ ] Preview a share image, cancel, then preview with distance hidden. Confirm route, dates and health readings are absent. Only use the Share button when you intend to send an image.
- [ ] Check existing coaches and offline phase audio. The new contextual notes appear as text until the matching files from `scripts/EleRun-Coach-Moments.csv` are bundled. Check exact MP3 filenames and run CoachRecordingTests after adding recordings.

### 3. Performance intelligence

- [ ] Open Progress → Your week on the mountain. Compare with saved workouts through the same point last week. Verify the Monday boundary, a day with two workouts, active time, days with a 10-minute workout, completed plans and longest fully completed jog.
- [ ] Repeat a matching GPS plan, then check pace. Different intervals, edited distances or a GPS gap should not produce a pace comparison. Open a personal record and verify its source workout.
- [ ] Check the heart-rate section with and without enough matching recordings. Request recovery readings explicitly and check the reported times and values. Missing data should stay missing. Confirm the cardio age trend is unchanged by a medal or a workout alone.

### 4. Apple Watch independence

- [ ] Try Quick workout on Watch with sync off. Finish without a phone and review Watch history. Turn sync on for a new session and confirm only that session reaches iPhone.
- [ ] From iPhone setup choose Send to Apple Watch. Wait for Start on Watch. Leave the phone behind and check GPS, heart rate, elapsed time, pace, countdown, coach audio, wrist taps and auto-pause. Check manual pause separately.
- [ ] Save offline, reopen both apps, and allow transfer to complete. Check that the pending count clears and exactly one workout appears. Retry sync, relaunch both apps and confirm totals stay the same.
- [ ] Test a changed or cancelled plan before starting. Interrupt an offline test and check the partial save/discard prompt. On a mirrored workout, swipe to the mountain then check Pause. Verify a provisional summit counts only after saving.

### 5. The EleRun journey

- [ ] Open Awards → Mountain expeditions → Medals, gear and history. Compare confirmed gain with the same saved outdoor recordings. Indoor, unreliable GPS and sample workouts should not unlock stops.
- [ ] In a test profile cross a camp and summit. Open the source workout from history, equip the trail light, relaunch and check it persists. Restore the ember light. A newer edit or deletion that removes eligibility should also remove the milestone and its active color.
- [ ] Confirm that all 8 summits and 24 camps describe virtual progress. Preview a summit card and inspect the image before sharing.

## Record a finding

Include build, device, OS, workout type, elapsed time, connectivity, result expected and result observed. Keep exact routes, personal health readings and identifiers out of shared reports.
