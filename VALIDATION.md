# EleRun · Elevate Your Run

## Release checks for 1.2.0 (29)

Record the build shown in TestFlight for each pass. Results from build 26 are a useful baseline. Don't use build 28 for the Watch checks: its Watch app closes when the iPhone answers its screen request, fixed in build 29. Repeat the checks below on the new candidate before treating these changes as verified. A compiler check or a rendered preview cannot validate the paired devices.

### Before the beta

- [x] Verified revision `c8be324` on December 21, 2026 with iPhone 18 Pro, iOS 27.2 Simulator. All 217 tests across 26 suites passed with zero failures, known issues or skips. Xcode reported no runtime warnings. All 3,245 phone MP3s and three Watch cues in the simulator app matched their source files. The phone, widget and Watch reported 1.2.0 (27).
- [x] On December 21, 2026, revision `a25ac7a` passed all 217 tests again, then archived and exported a signed 1.2.0 (27) build. The app, widget and Watch executables matched their archived UUIDs. The IPA contained all 3,245 original iPhone recordings, including the 168 personalized clips, and all three Watch cues. Bundle IDs, version, HealthKit, App Group and independent Watch settings passed the export checks.
- [x] On December 21, 2026, Xcode Organizer confirmed the upload of EleRun 1.2.0 (27) to App Store Connect for TestFlight. The upload used the verified archive with automatic distribution signing and no build renumbering. The next local build is 1.2.0 (28). No public App Store submission was made.
- [x] App Store Connect marked the December 21 upload of 1.2.0 (27) Complete. TestFlight lists the build under both existing internal testing groups.
- [x] On December 24, 2026, revision `3d7e368` passed all 231 tests across 27 suites on the iPhone 18 Pro simulator with iOS 27.3. No failures, known issues, skips or runtime warnings.
- [x] On December 24, 2026, the same code ran on the Apple Watch Series 12 (46mm) simulator with watchOS 27.3. An outdoor Quick workout started, recorded without a break for 80 seconds in the background, paused, resumed, finished and saved. The app never closed by itself. Standing still for 46 seconds with auto-pause off added no GPS gap. Finishing a sent plan asked how it felt and saved the answer. That recording was placed on the simulator by hand, because the paired iPhone simulator didn't offer Send to Apple Watch. Sending a plan, syncing the answer and reconnecting after iPhone reopens still need real devices.
- [x] On December 24, 2026, `scripts/testflight.sh` tested, archived, checked and uploaded EleRun 1.2.0 (28) to App Store Connect for TestFlight. The signed Watch app has the workout, location and audio background modes and its privacy file. The next local build is 1.2.0 (29). No public App Store submission was made.
- [x] App Store Connect finished processing 1.2.0 (28) on December 24, 2026, and TestFlight lists it.
- [x] On December 25, 2026, revision `77ffac8` passed all 250 tests on the iPhone 17e simulator with iOS 27.3, and the same 250 with Thread Sanitizer and with Address Sanitizer. No failures, skips or sanitizer reports.
- [ ] Create the subscription `app.rork.7j5j2p2uu7hr0fcg8wx53.monthly` in App Store Connect before uploading build 29. Without it nobody can subscribe, so workouts stay locked.
- [ ] Upload 1.2.0 (29) with `scripts/testflight.sh` and confirm that TestFlight lists it.
- [ ] Install 1.2.0 (29) through TestFlight on iPhone and the paired Apple Watch. Confirm the version on both devices before starting the AirPods 3 and workout checks below.

For the next candidate, double-click `Test-EleRun.command` for simulator tests alone or `Verify-EleRun.command` for tests followed by a signed export without upload. Check the revision, destination and suite selection in `build/tests/` and the archive in `build/testflight/`. For a fresh authorized upload, `scripts/testflight.sh` runs the tests, archives, verifies and uploads, then advances the build number. Avoid repeating an upload already completed in Organizer.

### Subscription for 1.2.0 (29)

TestFlight never charges. A subscription started there renews about once a day for about a week, then ends. Never delete your own copy of EleRun for these checks: that erases its data.

- [ ] After the update, EleRun opens on the subscription page. Check the price, the trial and its end date. Your data → Export backup file should work before subscribing.
- [ ] Start the trial. Today should open with your history, units and plan unchanged. With EleRun open on the iPhone, the Watch app should unlock too.
- [ ] Open You → EleRun Monthly and cancel. EleRun should stay open until the period ends, then show the subscription page. Subscribe again.
- [ ] On the subscription page, tap Restore purchases while subscribed with the same Apple Account.
- [ ] With an active subscription, turn on airplane mode, close and reopen EleRun, and start a workout.
- [ ] Open You → Support EleRun. Check the names and prices of the three tips, and that a tip unlocks nothing.

### Watch connection regression for 1.2.0 (29)

A phone-started run on build 27 can leave the Watch on “Connecting to iPhone…” with only the local heart rate. The iPhone can still save the workout with heart rate. Repeat the check with the fix on both devices before marking this resolved.

- [x] December 22, 2026. Xcode ran 222 tests across 26 suites on the iPhone 18 Pro simulator with iOS 27.2. All passed, including five new Watch recovery tests. No skips, expected failures or runtime warnings. The physical connection still needs verification.
- [ ] Launch EleRun on iPhone and immediately start a short interval workout with the Watch as a companion. Check the first phase, countdown and elapsed time on the Watch, then lock the phone. Start only one recording.
- [ ] Repeat with a cold Watch launch. If the first screen goes missing, check automatic recovery or tap Retry connection. A backup screen should show the current interval and Controls on iPhone. It must not change the phone timer or start an independent workout.
- [ ] Briefly take the Watch out of range. After two missed updates, check that stale controls disappear. Pause on iPhone, bring the devices together and verify the Watch catches up to Paused. Confirm that a restored mirror brings back Resume, with no duplicate taps or timer jumps.
- [ ] End and save on iPhone. Confirm one workout, the recorded route and any available heart rate samples. Start another session and verify no stale status, pause or end from the previous run. Repeat with a Watch-only Quick Workout and verify the phone recovery screen never appears.

### 1. Protect the run

- [ ] Back up test history under You → Data. With disposable test data on a spare installation, restore the backup and compare workout count, dates, routes, heart rate graphs, units, progress and reminders. Never erase a live profile for this test.
- [ ] Start outdoors on iPhone. Lock the phone, walk a measured route, stop, move, manually pause and resume. Check elapsed time, distance, route gaps and one saved workout. Check that a manual pause stays paused until resumed.
- [ ] During a short test workout interrupt audio, disconnect and reconnect AirPods 3, then listen to the next transition. Check for overlapping voices, late cues, music volume returning and unexpected speaker playback. Use Watch to check the heart rate display.
- [ ] Let outdoor auto-pause engage. Disconnect AirPods 3, start walking and reconnect. Confirm the timer remains stopped until you choose Resume. Check the first location and Watch heart reading after resuming. There should be no jump from a point captured during the pause. Repeat with a standalone Watch workout.
- [ ] Check an interrupted workout and a cancelled workout separately. Confirm recovery or a clear save/discard choice. A discarded session should grant no distance, training credit, XP or medals.
- [ ] On a disposable test profile, manually pause an iPhone workout. Close and reopen the app twice while it stays paused. Resume once and save after another interval. Check elapsed time, the gap in the route and that new heart rate samples appear after Resume.
- [ ] Record start and end battery levels, duration, GPS mode and audio for the same route as build 26. Repeat on an older supported iPhone if available. Review launch and scroll behavior with a long workout history.

### 2. The premium experience

- [ ] On Today, check the mountain and trail before starting, mid-session and after saving. Confirm the time of day and seasonal details. Dawn and dusk lighting follows the local clock around 5 am and 9 pm. Check that motion settles after 21 seconds. Repeat with Reduce Motion, VoiceOver, large text and Low Power Mode. Confirm there is a readable static version.
- [ ] Save a planned session and review the finish, one relevant coach note, rewards and next workout. Check the first mile or jog with disposable history. Try a previous route with Ghost. The cue should refer to the correct prior workout.
- [ ] Preview a share image, cancel, then preview with distance hidden. Confirm route, dates and health readings are absent. Only use the Share button when you intend to send an image.
- [ ] Enable Voice, Chatty and Adaptive. Repeat the same completed easy interval plan. Confirm one warm-up cue with no overlap. A matching new recording should recall the previous jog count. Missing audio should retain the familiar warm-up. Try a short or different prior plan and confirm no unsupported count. Repeat with a plan sent to Watch.
- [ ] Run `python3 scripts/check-coach-scripts.py` and CoachRecordingTests. Expect 72 openings and 96 notes across eight coaches. Listen to a clip per coach with AirPods 3. Tap Play coach note and compare the spoken words with the transcript. Include the Spanish return, Ghost and fitness lines. Check the exported iPhone app with `python3 scripts/check-coach-scripts.py --bundle /path/to/EleRun.app` before upload.
- [ ] Check that Ghost refers to the last matched GPS position. A gap or stale position should suppress the lead. Check two workouts on the third active day. Only the first qualifying one should trigger the consistency note.

### 3. Performance intelligence

- [ ] Open Progress → Your week on the mountain. Compare with saved workouts through the same point last week. Verify the Monday boundary, a day with two workouts, active time, days with a 10-minute workout, completed plans and longest uninterrupted jog interval.
- [ ] Pause halfway through a jog interval, resume and complete it. Verify completed-plan credit remains, with no new uninterrupted-jog record for that interval. Compare Sunday’s local recap and the previous Sunday link on Monday. Check a week with too little matching data.
- [ ] Repeat a matching GPS plan, then check pace. Different intervals, edited distances or a GPS gap should not produce a pace comparison. Open a personal record and verify its source workout.
- [ ] Check the heart-rate section with and without enough matching recordings. Request recovery readings explicitly and check the reported times and values. Missing data should stay missing. Confirm the cardio age trend is unchanged by a medal or a workout alone.

### 4. Apple Watch independence

- [ ] Try Quick workout on Watch with sync off. Finish without a phone and review Watch history. Turn sync on for a new session and confirm only that session reaches iPhone.
- [ ] From iPhone setup choose Send to Apple Watch. Wait for Start on Watch. Leave the phone behind and check GPS, heart rate, elapsed time, pace, countdown, coach audio, wrist taps and auto-pause. Check manual pause separately.
- [ ] Outdoors, start a workout on the Watch alone and walk 10 minutes with your wrist down. Distance, coach audio and wrist taps should keep going, with no GPS gaps in the summary.
- [ ] Stand still for 30 seconds twice during an outdoor workout, once on iPhone and once on the Watch alone. The summary should show no GPS gaps, and any climb should count toward the GPS mountain.
- [ ] During an iPhone workout, close EleRun on iPhone, reopen it and tap Resume. The Watch should show the workout again within a few seconds. Repeat, but finish without Resume: the Watch should return to its start screen.
- [ ] Finish a sent plan on the Watch. It should ask how the session felt. After syncing, the answer should appear on the workout in iPhone history. A Quick workout should not ask.
- [ ] Save offline, reopen both apps, and allow transfer to complete. Check that the pending count clears and exactly one workout appears. Retry sync, relaunch both apps and confirm totals stay the same.
- [ ] Test a changed or cancelled plan before starting. Interrupt an offline test and check the partial save/discard prompt. On a mirrored workout, swipe to the mountain then check Pause. Verify a provisional summit counts only after saving.

### 5. The EleRun journey

- [ ] Open Awards → Mountain expeditions → GPS gain. Compare confirmed gain with the same saved outdoor recordings. Indoor, unreliable GPS and sample workouts should grant no GPS progress.
- [ ] Choose Active time and follow Mount Fuji. Record two indoor sessions totaling 30 active minutes on a new test profile. Include a pause. Check the first camp at 7 min 30 sec and the Primrose Hill medal at 30 min. Confirm Mount Fuji stays selected and no elevation appears in the GPS totals. Check a flat walk as well.
- [ ] In Medals, gear and history, equip a light on each route. Relaunch, switch routes and compare their medals, lights and history. Verify a backup restores the choices. A manual entry or an edit extending a workout should add no recorded minutes.
- [ ] Check that the Active time summit card uses hours or minutes and the GPS card uses metres or feet. The live Watch climb still uses GPS. A synced recording should add active time once on iPhone.
- [ ] In a test profile cross a camp and summit. Open the source workout from history, equip the trail light, relaunch and check it persists. Restore the ember light. A newer edit or deletion that removes eligibility should also remove the milestone and its active color.
- [ ] Confirm that all 8 summits and 24 camps describe virtual progress. Preview a summit card and inspect the image before sharing.

## Record a finding

Include build, device, OS, workout type, elapsed time, connectivity, result expected and result observed. Keep exact routes, personal health readings and identifiers out of shared reports.
