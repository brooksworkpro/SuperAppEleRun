# EleRun

**Purpose: lower each person's cardio age to a good number, then keep building on it.** Every change should keep this in view. The plan is built around cardio age: goals beside the current cardio age on Today and Progress, and Build, Raise and Keep phases that add weekly interval sessions once a jogging base is in place (`.superapp/memory/training.md`). Cardio age changes only from measured results (or the profile estimate), never from workouts, and goals are aims, never predictions.

Native SwiftUI iPhone app for walk/jog training and heart fitness: adaptive offline walk & jog plans, GPS workouts with voice coaching and a Live Activity, live heart rate on iOS 26+ (AirPods Pro 3, Powerbeats Pro 2, Bluetooth straps), guided fitness tests, a cardio-age estimate, awards and a customizable runner. Dark only, neon-orange "Ember" branding. A $2.99 monthly subscription with a one-week trial opens the person's own plan (App Store price, StoreKit 2); optional App Store tips unlock nothing.

This file is the short guide. The detailed, authoritative notes live in `.superapp/memory.md` and `.superapp/memory/*.md` (data, storage, training, fitness tests, coaching, payments, design). Read the relevant note before changing a feature, and update it when a decision changes.

## Layout
- `EleRun/` app target (SwiftUI, Swift 6, iOS 17+, iPhone only, portrait).
- `EleRunWidgets/` widget extension: Live Activity with lock-screen pause/resume, and the small and medium Home Screen widget.
- `WorkoutShared/` sources compiled into the app and widgets (ActivityKit attributes, pause intent).
- `EleRunWatch/` Apple Watch app (watchOS 10+, bundle `app.rork.7j5j2p2uu7hr0fcg8wx53.watchkitapp`), embedded in the iPhone app: iPhone-mirrored sessions, Quick Workout and single-use plans sent to the Watch. See coaching-and-summary.md for independent recording and delivery.
- `WidgetShared/` sources compiled into the app and widgets (the widget's file format and what it says each day).
- `WatchShared/` sources compiled into the app and the watch app (message format, heart rate zone, discard-only builder closing).
- `EleRunTests/` unit tests (Swift Testing): the regression checks for training, cardio-age phases, weeks, Today's wording, the climb's trail and sky, reminders, the widget, awards, elevation, live heart rate, the watch link, workout files and the coach recordings.
- `scripts/` voice-line scripts and coach-audio production tools, plus `test.sh` and `testflight.sh`.
- `Branding/` source artwork. The app icon in `Assets.xcassets` is used verbatim.
- No packages. The subscription and the tips use Apple's StoreKit 2 directly; the owner ruled out RevenueCat and any other third-party tool (December 2026).

## Build
- `project.yml` (XcodeGen) is the source of truth. Never hand-edit `EleRun.xcodeproj`. After any change to `project.yml`, regenerate and commit the result:
  ```bash
  xcodegen generate
  ```
  Keep `settingPresets: none` in `project.yml`: XcodeGen's default presets would add settings the project never had, including making the app universal (iPad). The project-level `SDKROOT: iphoneos` stays set by hand: with the watch target the project is multi-platform and XcodeGen would leave it out; the watch target overrides it.
- The Homebrew installer switched `xcode-select` to the Command Line Tools. Command-line builds need full Xcode, so prefix them with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` (the TestFlight script does this itself), or switch back with `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`.
- Simulator build (the owner has no Developer Mode device, so the Simulator and the tests are the only local checks):
  ```bash
  xcodebuild -project EleRun.xcodeproj -scheme EleRun -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -derivedDataPath build/DerivedData build
  ```
  The EleRun scheme builds and embeds the watch app. To build or run the watch app on its own in a watch Simulator, use the `EleRunWatch` scheme:
  ```bash
  xcodebuild -project EleRun.xcodeproj -scheme EleRunWatch -configuration Debug -destination 'platform=watchOS Simulator,name=Apple Watch Series 12 (46mm)' -derivedDataPath build/DerivedDataWatch build
  ```
- Tests: run them after every change. They run in the iPhone Simulator, in memory, inside the app:
  ```bash
  scripts/test.sh
  ```
  On macOS, double-click `Test-EleRun.command` in the checkout to run these same tests without a release. The script prefers an already booted compatible iPhone, then the newest installed compatible runtime. It preserves each run in its own folder under `build/tests/` with the revision, destination and suite selection. Set `SIMULATOR` for a specific name or `SIMULATOR_ID` for an exact device.
  Pass suite names to run only those (`scripts/test.sh CardioPlanChecks`). The tests write the training numbers out themselves (`EleRunTests/TrainingNumbers.swift`), so a changed number fails. If a test fails on existing behavior, report it; don't change the app just to make it pass.
- TestFlight: `scripts/testflight.sh` runs the tests first and stops if any fail (`--skip-tests` only when the owner asks). It reads the version (`MARKETING_VERSION`) and build number (`CURRENT_PROJECT_VERSION`) from `project.yml`, archives Release, verifies and uploads to App Store Connect (`--no-upload` stops before the upload). After a successful upload it raises the build number by 1, regenerates and commits "Next build number: N" locally; push it with the task's other commits. A failed build or upload leaves the number unchanged, so the next try reuses it. The script also checks the embedded watch app: its bundle ID, companion ID, version, background modes (workout, location, audio), privacy file, Health usage text and its HealthKit entitlement, and that the app and the widget extension have exactly the App Group. Commit `project.yml` changes before uploading: the script refuses if it or `EleRun.xcodeproj` has uncommitted changes. The owner tests only through TestFlight.
- Version `1.2.0` stays unless the owner says otherwise. Its builds count up from 20 (20, 21, 22…). Version 1.1.0 used timestamp build numbers (such as 202612140031), and App Store Connect needs a higher build number within a version, so don't go back to it. If App Store Connect ever rejects a build number as already used, raise `CURRENT_PROJECT_VERSION` by 1 by hand.

## Signing and identity (do not change)
- Automatic signing, team `DXUVM4ZPS6` (Travis Brooks), from Xcode › Settings › Accounts.
- Bundle IDs: app `app.rork.7j5j2p2uu7hr0fcg8wx53`, widgets `app.rork.7j5j2p2uu7hr0fcg8wx53.widgets`.
- `project.yml` must keep `com.apple.developer.healthkit: true` for every configuration, including Release/archive, plus both Health usage descriptions. Sign in with Apple was removed; the TestFlight script fails if it comes back. Confirming entitlements needs a real signed archive/export inspection, not a simulator build.
- The App Group `group.app.rork.7j5j2p2uu7hr0fcg8wx53` is on the app and the widget extension in every configuration (owner approved, Task 14), only for the widget's one file. The first archive after adding it needs Xcode signed in, so automatic signing can register the group.
- Never delete the app, reset the journal or permissions to repair signing.

## Rules that apply everywhere
- Don't change behavior unless asked: preserve controls, layout, copy, calculations, unlocks, saved data formats and IDs. Visual work never changes training, rewards, units, Health, backup files/restore/erase, purchases or coach playback.
- Data stays on the phone: no accounts, cloud sync or iCloud health data (Apple guideline 5.1.3(ii)). Everything lives in Application Support `EleRun/` and is part of the person's iPhone backup:
  - `health-journal-v1.json`: the journal, with each workout's summary;
  - `workouts/<workout id>`: one compressed file per workout with its route points and heart rate readings;
  - `active-session.json`: the workout in progress.
  The Watch also holds explicitly prepared plans and independent recordings locally. A paired-device transfer uses WatchConnectivity. The widget's file in the App Group folder contains session names and minutes for 4 weeks, the state, the cardio age label, the next check date and the colorway's colors. Never workouts, routes or heart rate.
- The plan, awards, Today and Progress read only the journal; only the workout summary screen, Health export and backups open workout files. Saving, including the workout-in-progress checkpoints, runs off the main thread.
- You › Data has Export backup file (one `.elerun` archive), Restore from file (`.elerun` or older `.json`, safety copy first) and Erase all data and start over.
- Reminders (You › Training, last first-run step) are off until turned on, local, silent and at most one per planned day. The toggle and time stay on this phone, not in the saved data. `UpcomingDays` is the one list of days ahead and `refreshUpcoming()` the one place that rebuilds reminders and the widget's file from it. Details: `data.md`.
- Atomic writes; never overwrite unreadable data without a copy; seed samples only when no journal exists. Details: `data.md`, `storage.md`.
- Science honesty: cardio age is an estimate (HUNT3 interpolation), not biological age or clinical validation. The hard-effort heart rate target (85–95% of 211 − 0.64 × age, Nes 2013; typical error about 11 bpm) is an estimate; breathing stays the main guide. Interval sessions follow NTNU's 4×4 (Helgerud 2007, a small 8-week study of young, moderately trained men); Build follows ACSM 2011 (lower intensities suit people who are quite unfit). Describe both plainly, never as a promise. No fake "Connected", Pro or medical claims; no workout-generated fitness gains. Walk & jog progression caps each planned session's jogging at 10% above the most jogging in one finished session in the past 30 days. It follows Frandsen et al. (BJSM 2025), an observational study, so it's a guide, not a guarantee; a weekly 10% rule didn't reduce injuries in novices (Buist 2008). Say so plainly; never call it proven safe.
- "This week" is Monday to Sunday everywhere, through `MondayWeek` (never `weekOfYear` intervals). XP, levels and the Active Week medal use `RewardWeeks`, which keeps the old grouping before its changeover Monday so nobody loses what they earned. Move that date only if it has passed before the first build with it is uploaded; never after.
- Copy: short and direct, no motivational filler or scattered disclaimers. Use "profile/progress/history/data", never "journal" in UI. Only the You tab carries "Consult your doctor prior to exercise. This app is not health advice."
- Every big cardio age is the climb (`ClimbScene`, `.superapp/memory/design.md`): the number rising behind a mountain. On Today, today's session is the light on its trail; on the welcome, the end of setup, after a fitness check and in the theme preview the trail is unlit. The scene takes inputs and never reads the store; its numbers live in `climb-trail.json`; the sky follows the phone's clock, never location; nothing moves off screen, and Reduce Motion or VoiceOver shows the final state.
- Never build the cardio-age dial (gauge) again: it was deleted in Task 17. The big number is digits only, centered on the summit: 25 and 75 carry no “≤” or “+” there.
- Design: use `Theme.swift` tokens and `DesignSystem.swift` components; dark only; five tabs Today/Plan/Progress/Awards/You. Routine taps stay silent; haptics only for workout start/phase/finish, holds, milestones/rewards and test reveals, gated by the You haptics setting.
- Apple Health is optional and read-private; never infer denial, never write silently. On iOS 26+ every workout and fitness check runs an iPhone workout session for live heart rate; its builder's workout is always discarded, never saved (`LiveHeartRate.close`). HealthKit itself saves a sensor's heart rate samples during the session. iOS 17–25 behave as before (`coaching-and-summary.md`). When the paired Apple Watch has EleRun, the watch runs the workout session instead and mirrors it to the iPhone (messages go only between the paired devices); it discards its builder's workout too. Heart rate source order: Apple Watch, then a sensor, then the after-the-run Health lookup. The watch never costs the iPhone workout anything: if it doesn't start in 10 s or drops, the iPhone carries on with its own sources. The external tip link is permanently removed.
- Subscription (owner decision, December 2026; `payments.md`): never call EleRun or a feature free; "free" is only for the trial itself, always next to the price. The paywall (`SubscribeView`) stands in place of the tabs once someone has their own plan and no access. It never cuts into a workout, its review or a fitness check, and export, restore and erase stay open from it. The sample stays open to look around. Access comes from Apple's records on the phone (`SubscriptionStore`), with 3 days of grace when a renewal hasn't been heard of. Purchases go through Apple; nothing else leaves the paired devices.
- Regression checks belong in `EleRunTests`, in memory; keep check code out of the app target. Remove preview/review fixtures before committing.

## Testing limits
The Simulator cannot confirm real motion, locked-screen GPS, coaching audio/ducking, haptics, live heart rate from a sensor or Apple Watch, workout mirroring between iPhone and watch, wrist taps, Health export or distribution entitlements. Say so rather than claiming them; those need a TestFlight build on the owner's iPhone.
