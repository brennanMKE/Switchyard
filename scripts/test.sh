#!/bin/zsh
# test.sh — run the YardKit package suite and print a one-line verdict.
#
# Usage:  scripts/test.sh [swift test args…]        e.g. scripts/test.sh --filter StatusLine
#
# The full log goes to build/logs/test-<time>.log; nothing else is printed
# unless something fails, so an agent's context gets a verdict, not 2,600 lines.
#
# Exit codes:
#   0  every `Test run with N tests` line passed, and at least one ran
#   1  a test failed, or the build failed (first failures are printed)
#   2  the run finished but printed no `Test run with` line — nothing ran,
#      which is a failure, never a pass (CLAUDE.md: #0157, #0180)
#   3  every test passed, but a test left a fixture directory behind (#0827)
setopt ERR_EXIT PIPE_FAIL
cd "${0:A:h}/.."
mkdir -p build/logs
zmodload zsh/datetime
strftime -s stamp '%Y%m%d-%H%M%S' $EPOCHSECONDS
log="build/logs/test-$stamp.log"

# Fixtures go in a directory of this run's own, so leftovers can be counted
# without listing the whole temporary directory, and are removed regardless.
export YARD_FIXTURE_DIRECTORY=$(mktemp -d -t yard-test-run)
trap 'rm -rf "$YARD_FIXTURE_DIRECTORY"' EXIT

set +e
( cd YardKit && swift build && swift test "$@" ) > "$log" 2>&1
rc=$?
set -e

runs=("${(@f)$(grep -E 'Test run with [0-9]+ tests?\b' "$log" || true)}")
runs=(${runs:#})
total=0
nums=()
for line in $runs; do
  n=${${line#*Test run with }%% test*}
  nums+=$n
  (( total += n ))
done
counts=${(j: / :)nums}

if (( rc == 0 )) && (( ${#runs} > 0 )) && ! grep -q '✘ Test run' "$log"; then
  leftovers=("$YARD_FIXTURE_DIRECTORY"/*(ND:t))
  if (( ${#leftovers} > 0 )); then
    print "FAIL: tests passed but left ${#leftovers} fixture directories behind (missing \`defer { repo.destroy() }\`?) — $log"
    print -l -- ${leftovers[1,10]}
    exit 3
  fi
  print "PASS: $total tests in ${#runs} runs ($counts) — $log"
  exit 0
fi

if (( ${#runs} == 0 )); then
  print "FAIL: no 'Test run with' line — nothing ran (exit $rc) — $log"
  grep -E 'error:' "$log" | head -15 || true
  exit 2
fi

print "FAIL: exit $rc, $total tests in ${#runs} runs ($counts) — $log"
grep -E '^✘ Test [^r]|error:' "$log" | head -20 || true
exit 1
