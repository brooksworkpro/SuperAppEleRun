#!/bin/bash
# Run the EleRun tests (the EleRunTests target) in the iPhone Simulator.
#
#   scripts/test.sh                        run every test
#   scripts/test.sh CardioPlanChecks       run one test suite (more than one is fine)
#
# Every failure is reported; one failing check doesn't stop the rest. The exit status
# is 0 only when tests ran and none failed. SIMULATOR names another Simulator.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

# Building needs full Xcode, not the Command Line Tools (see testflight.sh).
if [[ -z "${DEVELOPER_DIR:-}" && "$(xcode-select -p)" != *.app/Contents/Developer ]]; then
  export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

SIMULATOR="${SIMULATOR:-iPhone 18 Pro}"
OUT="$ROOT/build/tests"
RESULT="$OUT/EleRunTests.xcresult"
rm -rf "$OUT" && mkdir -p "$OUT"

ONLY=()
for suite in "$@"; do ONLY+=("-only-testing:EleRunTests/$suite"); done

printf '==> Testing EleRun on %s\n' "$SIMULATOR"
xcodebuild test \
  -project EleRun.xcodeproj \
  -scheme EleRun \
  -configuration Debug \
  -destination "platform=iOS Simulator,name=$SIMULATOR" \
  -derivedDataPath build/DerivedData \
  -resultBundlePath "$RESULT" \
  ${ONLY[@]+"${ONLY[@]}"} > "$OUT/test.log" 2>&1 && STATUS=0 || STATUS=$?

[[ -d "$RESULT" ]] || fail "the tests didn't run; see $OUT/test.log"
xcrun xcresulttool get test-results summary --path "$RESULT" --compact > "$OUT/summary.json" 2>/dev/null \
  || fail "the tests didn't run; see $OUT/test.log"
count() { plutil -extract "$1" raw -o - "$OUT/summary.json" 2>/dev/null || echo 0; }
PASSED="$(count passedTests)" FAILED="$(count failedTests)" KNOWN="$(count expectedFailures)" SKIPPED="$(count skippedTests)"

if [[ "$FAILED" != 0 || $STATUS -ne 0 ]]; then
  # Each failed expectation with its file and line; a broken rule can fail thousands of times.
  grep -E '✘ .*recorded an issue|\.swift:[0-9]+:[0-9]+: error: ' "$OUT/test.log" | sort -u | head -40 || true
  fail "$FAILED failed, $PASSED passed, $SKIPPED skipped; every failure is in $OUT/test.log"
fi
[[ "$PASSED" != 0 ]] || fail "no tests ran; see $OUT/test.log"
printf 'OK: %s passed, 0 failed, %s known issues, %s skipped\n' "$PASSED" "$KNOWN" "$SKIPPED"
