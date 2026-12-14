#!/bin/bash
# Archive the EleRun Release build and upload it to App Store Connect (TestFlight).
#
#   scripts/testflight.sh              archive, verify, upload
#   scripts/testflight.sh --no-upload  archive and verify only
#
# Signing is automatic with the team signed in under Xcode > Settings > Accounts.
# The build number is a UTC timestamp (YYYYMMDDHHMM), so each upload is higher
# than every earlier one. Override with BUILD_NUMBER=... if ever needed.
# The marketing version comes from project.yml (1.1.0).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

TEAM_ID="DXUVM4ZPS6"
APP_ID="app.rork.7j5j2p2uu7hr0fcg8wx53"
EXPECTED_VERSION="1.1.0"
BUILD_NUMBER="${BUILD_NUMBER:-$(date -u +%Y%m%d%H%M)}"
UPLOAD=1
[[ "${1:-}" == "--no-upload" ]] && UPLOAD=0

OUT="$ROOT/build/testflight/$BUILD_NUMBER"
ARCHIVE="$OUT/EleRun.xcarchive"
mkdir -p "$OUT"

step() { printf '\n==> %s\n' "$*"; }
fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

# Archiving needs full Xcode, not the Command Line Tools (Homebrew's installer can
# switch xcode-select to those). Use Xcode.app unless DEVELOPER_DIR is already set.
if [[ -z "${DEVELOPER_DIR:-}" && "$(xcode-select -p)" != *.app/Contents/Developer ]]; then
  export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

# project.yml is the source of truth: regenerate so the archive matches it.
XCODEGEN="$(command -v xcodegen || true)"
[[ -z "$XCODEGEN" && -x /opt/homebrew/bin/xcodegen ]] && XCODEGEN=/opt/homebrew/bin/xcodegen
if [[ -n "$XCODEGEN" ]]; then
  step "Regenerating EleRun.xcodeproj from project.yml"
  "$XCODEGEN" generate --spec project.yml --quiet
else
  echo "warning: xcodegen not installed; using the committed EleRun.xcodeproj" >&2
fi

step "Archiving EleRun $EXPECTED_VERSION ($BUILD_NUMBER)"
xcodebuild \
  -project EleRun.xcodeproj \
  -scheme EleRun \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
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
rm -rf "$OUT/inspect" && mkdir "$OUT/inspect"
unzip -q "$IPA" -d "$OUT/inspect"
APP="$OUT/inspect/Payload/EleRun.app"
WIDGET="$APP/PlugIns/EleRunWidgets.appex"
plist() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Info.plist"; }

[[ "$(plist "$APP" CFBundleIdentifier)" == "$APP_ID" ]] || fail "unexpected app bundle ID"
[[ "$(plist "$WIDGET" CFBundleIdentifier)" == "$APP_ID.widgets" ]] || fail "unexpected widget bundle ID"
for bundle in "$APP" "$WIDGET"; do
  [[ "$(plist "$bundle" CFBundleShortVersionString)" == "$EXPECTED_VERSION" ]] || fail "$(basename "$bundle") version is not $EXPECTED_VERSION"
  [[ "$(plist "$bundle" CFBundleVersion)" == "$BUILD_NUMBER" ]] || fail "$(basename "$bundle") build number is not $BUILD_NUMBER"
done

ENTITLEMENTS="$(codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -convert xml1 -o - - )"
grep -q "<key>com.apple.developer.healthkit</key>" <<<"$ENTITLEMENTS" || fail "exported app is missing the HealthKit entitlement"
# EleRun is on-device only: Sign in with Apple was removed and must not come back.
if grep -q "<key>com.apple.developer.applesignin</key>" <<<"$ENTITLEMENTS"; then
  fail "exported app still has the Sign in with Apple entitlement"
fi
grep -q "<key>beta-reports-active</key>" <<<"$ENTITLEMENTS" || fail "exported app is not signed for App Store/TestFlight distribution"
echo "OK: bundle IDs, version $EXPECTED_VERSION ($BUILD_NUMBER), HealthKit entitlement, no Sign in with Apple"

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
grep -q "EXPORT SUCCEEDED" "$OUT/upload.log" || fail "upload failed; see $OUT/upload.log"

step "Uploaded EleRun $EXPECTED_VERSION ($BUILD_NUMBER). It appears in TestFlight after App Store Connect finishes processing."
