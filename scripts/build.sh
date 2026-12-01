#!/bin/zsh
# build.sh — unsigned compile check of the app and its UI-test target, one-line verdict.
#
# Usage:  scripts/build.sh            app + `Switchyard UITests` build-for-testing
#         scripts/build.sh --app      app only
#
# Never signs (CODE_SIGNING_ALLOWED=NO) and never passes -allowProvisioningUpdates
# (CLAUDE.md, Code signing). The log goes to build/logs/build-<time>.log.
#
# Exit codes: 0 built; 1 failed (first errors printed); 3 a signing stop-word
# appeared — stop and report, do not retry (CLAUDE.md).
setopt ERR_EXIT PIPE_FAIL
cd "${0:A:h}/.."
mkdir -p build/logs
zmodload zsh/datetime
strftime -s stamp '%Y%m%d-%H%M%S' $EPOCHSECONDS
log="build/logs/build-$stamp.log"
unsigned=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO -quiet)

set +e
{
  xcodebuild build -project Switchyard.xcodeproj -scheme Switchyard \
    -destination 'platform=macOS' $unsigned
  app=$?
  if (( app == 0 )) && [[ "$1" != --app ]]; then
    xcodebuild build-for-testing -project Switchyard.xcodeproj -scheme 'Switchyard UITests' \
      -destination 'platform=macOS' -derivedDataPath build/DerivedData $unsigned
    exit $?
  fi
  exit $app
} > "$log" 2>&1
rc=$?
set -e

if grep -qE 'No signing certificate|private key is not installed|errSecInternalComponent|User interaction is not allowed' "$log"; then
  print "STOP: signing stop-word in the build — do not retry (CLAUDE.md) — $log"
  grep -E 'No signing certificate|private key|errSecInternalComponent|User interaction' "$log" | head -5
  exit 3
fi
if (( rc == 0 )); then
  print "PASS: build succeeded — $log"
  exit 0
fi
print "FAIL: build exit $rc — $log"
grep -E 'error:' "$log" | head -20 || true
exit 1
