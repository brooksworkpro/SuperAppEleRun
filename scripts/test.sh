#!/bin/bash
# Run the EleRun tests (the EleRunTests target) in the iPhone Simulator.
#
#   scripts/test.sh                        run every test
#   scripts/test.sh CardioPlanChecks       run one test suite (more than one is fine)
#
# Every failure is reported; one failing check doesn't stop the rest. The exit status
# is 0 only when tests ran and none failed. SIMULATOR names another Simulator.
# SIMULATOR_ID selects an exact device when several runtimes share a name.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

# Building needs full Xcode, not the Command Line Tools (see testflight.sh).
if [[ -z "${DEVELOPER_DIR:-}" && "$(xcode-select -p)" != *.app/Contents/Developer ]]; then
  export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

# A missing simulator service is different from a failed assertion. Check
# before starting a run or resolving dependencies. Prefer an already running
# iPhone, even when a newer but unused runtime is installed.
if ! DEVICES="$(xcrun simctl list devices available --json)"; then
  fail "CoreSimulator is unavailable. Run Test-EleRun.command on your Mac with Xcode installed. Previous test results were preserved."
fi
if [[ -z "${SIMULATOR:-}" && -z "${SIMULATOR_ID:-}" ]]; then
  SIMULATOR_ID="$(printf '%s' "$DEVICES" | python3 -c '
import json, sys
choices = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if ".iOS-" not in runtime:
        continue
    version = tuple(map(int, runtime.split(".iOS-")[1].split("-")))
    for phone in devices:
        name = phone["name"]
        if name.startswith("iPhone") and version >= (17,) and phone.get("isAvailable", True):
            running = phone.get("state") == "Booted"
            choices.append((running, version, name == "iPhone 18 Pro", name.endswith(" Pro"), name, phone["udid"]))
if not choices:
    sys.exit("Install an iOS 17 or later iPhone Simulator in Xcode.")
running, version, _, _, name, udid = max(choices)
print(name, "iOS", ".".join(map(str, version)), "(booted)" if running else "", file=sys.stderr)
print(udid)
')" || fail "No usable iPhone Simulator was found."
fi
SIMULATOR="${SIMULATOR:-iPhone 18 Pro}"
DESTINATION="platform=iOS Simulator,name=$SIMULATOR"
if [[ -n "${SIMULATOR_ID:-}" ]]; then
  DESTINATION="platform=iOS Simulator,id=$SIMULATOR_ID"
fi
# Preserve prior runs, including the last complete bundle when a new build
# fails to start. Separate folders also keep targeted reruns distinguishable.
mkdir -p "$ROOT/build/tests"
REVISION="$(git rev-parse --short HEAD 2>/dev/null || printf 'local')"
if ! git diff --quiet HEAD -- 2>/dev/null; then REVISION="$REVISION-modified"; fi
OUT="$(mktemp -d "$ROOT/build/tests/$(date +%Y%m%d-%H%M%S)-$REVISION.XXXXXX")"
RESULT="$OUT/EleRunTests.xcresult"
printf 'Results for %s in %s\n' "$REVISION" "$OUT"
printf 'Revision %s\nDestination %s\nSuites %s\n' "$REVISION" "$DESTINATION" "${*:-all}" > "$OUT/run.txt"

ONLY=()
for suite in "$@"; do ONLY+=("-only-testing:EleRunTests/$suite"); done

printf '==> Testing EleRun on %s\n' "$DESTINATION"
xcodebuild test \
  -project EleRun.xcodeproj \
  -scheme EleRun \
  -configuration Debug \
  -destination "$DESTINATION" \
  -derivedDataPath build/DerivedData \
  -resultBundlePath "$RESULT" \
  ${ONLY[@]+"${ONLY[@]}"} > "$OUT/test.log" 2>&1 && STATUS=0 || STATUS=$?

if [[ ! -d "$RESULT" ]]; then
  tail -12 "$OUT/test.log" >&2
  fail "The tests did not run. See $OUT/test.log"
fi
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
