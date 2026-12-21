#!/bin/bash
# Double-click in Finder to run just this checkout's tests.
set -u
cd "$(dirname "$0")" || exit 1
printf '\nEleRun • iPhone Simulator tests\n'
printf 'Project: %s\nRevision: ' "$PWD"
git log -1 --format='%h %s'
printf 'No archive, upload or physical device is involved.\n\n'
./scripts/test.sh
status=$?
if [[ $status -ne 0 ]]; then
  printf '\nTest run did not pass. See the diagnostics above.\n'
fi
if [[ -t 0 ]]; then read -r -p 'Press Return to close.' _; fi
exit "$status"
