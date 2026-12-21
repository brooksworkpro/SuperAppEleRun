#!/bin/bash
# Double-click in Finder to verify a signed release without uploading it.
set -u
cd "$(dirname "$0")" || exit 1
printf '\nEleRun • Signed build check\n'
printf 'Project: %s\nRevision: ' "$PWD"
git log -1 --format='%h %s'
printf 'Runs the simulator tests, then archives and checks the signed export.\n'
printf 'No TestFlight upload or build number change.\n\n'
./scripts/testflight.sh --no-upload
status=$?
if [[ $status -eq 0 ]]; then
  printf '\nSigned build verified. Nothing was uploaded.\n'
else
  printf '\nSigned build check stopped. See the diagnostics above. Nothing was uploaded.\n'
fi
if [[ -t 0 ]]; then read -r -p 'Press Return to close.' _; fi
exit "$status"
