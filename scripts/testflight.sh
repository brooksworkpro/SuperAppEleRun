#!/bin/bash
# Test, archive the EleRun Release build and upload it to App Store Connect (TestFlight).
#
#   scripts/testflight.sh               test, archive, verify, upload
#   scripts/testflight.sh --no-upload   test, archive and verify only
#   scripts/testflight.sh --skip-tests  don't run scripts/test.sh first (only when the owner asks)
#
# The tests run before anything is archived; if one fails, nothing is archived or uploaded.
# Signing is automatic with the team signed in under Xcode > Settings > Accounts.
# The version (MARKETING_VERSION) and build number (CURRENT_PROJECT_VERSION) come
# from project.yml. After a successful upload the script raises the build number
# by 1, regenerates the project and commits it as "Next build number: N" (not
# pushed). If the archive or upload fails, the number stays so the next try reuses it.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

TEAM_ID="DXUVM4ZPS6"
APP_ID="app.rork.7j5j2p2uu7hr0fcg8wx53"
APP_GROUP="group.$APP_ID"  # the widget's file, shared by the app and the widget extension

step() { printf '\n==> %s\n' "$*"; }
fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

UPLOAD=1 TESTS=1
for option in "$@"; do
  case "$option" in
    --no-upload) UPLOAD=0 ;;
    --skip-tests) TESTS=0 ;;
    *) fail "unknown option: $option (use --no-upload or --skip-tests)" ;;
  esac
done

# The value of a build setting that project.yml sets exactly once.
setting() {
  local values
  values="$(sed -nE "s/^[[:space:]]+$1:[[:space:]]*['\"]?([^'\"#[:space:]]+)['\"]?[[:space:]]*(#.*)?$/\1/p" project.yml)"
  [[ -n "$values" && "$(wc -l <<<"$values" | tr -d ' ')" == 1 ]] || fail "project.yml must set $1 exactly once"
  printf '%s' "$values"
}
VERSION="$(setting MARKETING_VERSION)"
BUILD_NUMBER="$(setting CURRENT_PROJECT_VERSION)"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "MARKETING_VERSION in project.yml is not like 1.2.0: $VERSION"
[[ "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]] || fail "CURRENT_PROJECT_VERSION in project.yml is not a whole number: $BUILD_NUMBER"

# The next build number is committed to these files, so they must hold nothing else uncommitted.
if [[ $UPLOAD -eq 1 ]] && ! git diff --quiet HEAD -- project.yml EleRun.xcodeproj; then
  fail "project.yml or EleRun.xcodeproj has uncommitted changes; commit them before uploading"
fi

# Archiving needs full Xcode, not the Command Line Tools (Homebrew's installer can
# switch xcode-select to those). Use Xcode.app unless DEVELOPER_DIR is already set.
if [[ -z "${DEVELOPER_DIR:-}" && "$(xcode-select -p)" != *.app/Contents/Developer ]]; then
  export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

# project.yml is the source of truth: regenerate so the archive matches it, and
# again after the upload to record the next build number.
XCODEGEN="$(command -v xcodegen || true)"
[[ -z "$XCODEGEN" && -x /opt/homebrew/bin/xcodegen ]] && XCODEGEN=/opt/homebrew/bin/xcodegen
[[ -n "$XCODEGEN" ]] || fail "xcodegen is not installed (brew install xcodegen)"
step "Checking the final coach recordings"
python3 scripts/check-coach-scripts.py
step "Regenerating EleRun.xcodeproj from project.yml"
"$XCODEGEN" generate --spec project.yml --quiet

if [[ $TESTS -eq 1 ]]; then
  step "Running the tests"
  scripts/test.sh || fail "the test run did not pass or could not start. Nothing was archived or uploaded."
else
  step "Skipping the tests (--skip-tests)"
fi

# A later retry or upload must preserve earlier signed exports and their logs.
BASE="$ROOT/build/testflight/$VERSION-$BUILD_NUMBER"
mkdir -p "$BASE"
OUT="$(mktemp -d "$BASE/$(date +%Y%m%d-%H%M%S).XXXXXX")"
ARCHIVE="$OUT/EleRun.xcarchive"
printf 'Release files in %s\n' "$OUT"

step "Archiving EleRun $VERSION ($BUILD_NUMBER)"
xcodebuild \
  -project EleRun.xcodeproj \
  -scheme EleRun \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  archive 2>&1 | tee "$OUT/archive.log" | grep -E 'error:|\*\* ' || true
[[ -d "$ARCHIVE" ]] || fail "archive failed; see $OUT/archive.log"

write_options() {  # $1 = export | upload
  cat > "$OUT/ExportOptions-$1.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$1</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST
}

# Export locally first so the distribution-signed app can be checked before upload.
step "Exporting the App Store build for inspection"
write_options export
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$OUT/ExportOptions-export.plist" \
  -exportPath "$OUT/export" \
  -allowProvisioningUpdates > "$OUT/export.log" 2>&1 || fail "export failed; see $OUT/export.log"

step "Verifying the exported app"
IPA="$(ls "$OUT"/export/*.ipa)"
mkdir "$OUT/inspect"
unzip -q "$IPA" -d "$OUT/inspect"
APP="$OUT/inspect/Payload/EleRun.app"
WIDGET="$APP/PlugIns/EleRunWidgets.appex"
WATCH="$APP/Watch/EleRunWatch.app"
plist() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Info.plist"; }

[[ "$(plist "$APP" CFBundleIdentifier)" == "$APP_ID" ]] || fail "unexpected app bundle ID"
[[ "$(plist "$WIDGET" CFBundleIdentifier)" == "$APP_ID.widgets" ]] || fail "unexpected widget bundle ID"
python3 scripts/check-coach-scripts.py --bundle "$APP"
# The Apple Watch app is embedded in the iPhone app and belongs to it.
[[ -d "$WATCH" ]] || fail "exported app is missing the Apple Watch app (Watch/EleRunWatch.app)"
[[ "$(plist "$WATCH" CFBundleIdentifier)" == "$APP_ID.watchkitapp" ]] || fail "unexpected watch app bundle ID"
[[ "$(plist "$WATCH" WKCompanionAppBundleIdentifier)" == "$APP_ID" ]] || fail "watch app doesn't name the iPhone app as its companion"
[[ "$(plist "$WATCH" WKApplication)" == "true" ]] || fail "watch app is not a watchOS app bundle"
plist "$WATCH" WKBackgroundModes | grep -q "workout-processing" || fail "watch app is missing the workout background mode"
for mode in location audio; do
  plist "$WATCH" UIBackgroundModes | grep -qw "$mode" || fail "watch app is missing the $mode background mode"
done
for bundle in "$APP" "$WATCH"; do
  [[ -s "$bundle/PrivacyInfo.xcprivacy" ]] || fail "$(basename "$bundle") is missing its privacy file"
done
[[ "$(plist "$WATCH" WKRunsIndependentlyOfCompanionApp)" == "true" ]] || fail "watch app is missing independent launch support"
plist "$WATCH" NSLocationWhenInUseUsageDescription >/dev/null || fail "watch app is missing its GPS usage text"
for cue in 5cd2f723d31a06da6fcded07 80a57cc4188755afddc40c5c 92b3a2729992c7c3edc87c33; do
  [[ -s "$WATCH/sarah_v3_$cue.mp3" ]] || fail "watch app is missing a Quick Workout cue"
done
plist "$WATCH" NSHealthShareUsageDescription >/dev/null || fail "watch app is missing its Health usage text"
plist "$WATCH" NSHealthUpdateUsageDescription >/dev/null || fail "watch app is missing its Health usage text"
for bundle in "$APP" "$WIDGET" "$WATCH"; do
  [[ "$(plist "$bundle" CFBundleShortVersionString)" == "$VERSION" ]] || fail "$(basename "$bundle") version is not $VERSION"
  [[ "$(plist "$bundle" CFBundleVersion)" == "$BUILD_NUMBER" ]] || fail "$(basename "$bundle") build number is not $BUILD_NUMBER"
done

for bundle in "$APP" "$WATCH"; do
  NAME="$(basename "$bundle")"
  ENTITLEMENTS="$(codesign -d --entitlements - --xml "$bundle" 2>/dev/null | plutil -convert xml1 -o - - )"
  grep -q "<key>com.apple.developer.healthkit</key>" <<<"$ENTITLEMENTS" || fail "$NAME is missing the HealthKit entitlement"
  # EleRun is on-device only: Sign in with Apple was removed and must not come back.
  if grep -q "<key>com.apple.developer.applesignin</key>" <<<"$ENTITLEMENTS"; then
    fail "$NAME still has the Sign in with Apple entitlement"
  fi
  grep -q "<key>beta-reports-active</key>" <<<"$ENTITLEMENTS" || fail "$NAME is not signed for App Store/TestFlight distribution"
done
# The app writes the widget's file into this shared folder; without it on both sides the
# widget can only say "Open EleRun".
for bundle in "$APP" "$WIDGET"; do
  GROUPS_FOUND="$(codesign -d --entitlements - --xml "$bundle" 2>/dev/null \
    | plutil -extract 'com\.apple\.security\.application-groups' json -o - - 2>/dev/null || true)"
  [[ "$GROUPS_FOUND" == "[\"$APP_GROUP\"]" ]] \
    || fail "$(basename "$bundle") must have exactly the App Group $APP_GROUP; it has: ${GROUPS_FOUND:-none}"
done
echo "OK: bundle IDs (app, widgets, watch), version $VERSION ($BUILD_NUMBER), HealthKit entitlement on the app and watch app, App Group on the app and widget, no Sign in with Apple"

if [[ $UPLOAD -eq 0 ]]; then
  step "Skipping upload (--no-upload). IPA: $IPA"
  exit 0
fi

step "Uploading to App Store Connect"
write_options upload
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$OUT/ExportOptions-upload.plist" \
  -exportPath "$OUT/upload" \
  -allowProvisioningUpdates 2>&1 | tee "$OUT/upload.log" | grep -E 'error:|\*\* |Upload succeeded' || true
grep -q "EXPORT SUCCEEDED" "$OUT/upload.log" || fail "upload failed; see $OUT/upload.log (build number $BUILD_NUMBER unchanged)"
step "Uploaded EleRun $VERSION ($BUILD_NUMBER). It appears in TestFlight after App Store Connect finishes processing."

# This number is now used in App Store Connect: the next upload gets the next one.
NEXT=$((BUILD_NUMBER + 1))
step "Next build number: $NEXT"
sed -i '' -E "s/^([[:space:]]+CURRENT_PROJECT_VERSION:[[:space:]]*)$BUILD_NUMBER([[:space:]]*)$/\1$NEXT\2/" project.yml
[[ "$(setting CURRENT_PROJECT_VERSION)" == "$NEXT" ]] || fail "uploaded $BUILD_NUMBER, but couldn't set CURRENT_PROJECT_VERSION to $NEXT in project.yml; set it by hand"
"$XCODEGEN" generate --spec project.yml --quiet || fail "uploaded $BUILD_NUMBER and set project.yml to $NEXT, but regenerating failed; run xcodegen generate and commit"
git commit --quiet -m "Next build number: $NEXT" -- project.yml EleRun.xcodeproj \
  || fail "uploaded $BUILD_NUMBER and set project.yml to $NEXT, but the commit failed; commit project.yml and EleRun.xcodeproj"
echo "Committed \"Next build number: $NEXT\" (not pushed)."
