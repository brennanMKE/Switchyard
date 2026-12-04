#!/bin/zsh
# ui-test.sh — run VM UI tests quietly; one verdict line plus any failed classes.
#
# Usage:  scripts/ui-test.sh [selector...]   (same selectors as run-ui-tests-vm.sh:
#         issue numbers, groups, class names, labels; the union runs in ONE VM)
#
# After a failure, rerun only the failed classes -- the FAIL output ends with
# the command (#0677). Never rerun the whole suite after a fix.
#
# UI tests run in the Tart VM (CLAUDE.md) and are milestone-end work: a review
# runs fast tests; the full `map`/`history`/all-spikes run happens once when a
# milestone's issues are done (issues/Issues.md, "When each kind of test runs").
#
# Waits for the shared VM slot, retries while the host is short of disk or
# memory (up to UITEST_WAIT_MIN minutes, default 60). Full log in build/logs/.
#
# Exit codes: 0 every test class passed and at least one ran; 1 a class failed;
# 2 nothing ran (selector matched no spike — a label word filters nothing);
# 75 the host never had the resources within the wait.
setopt PIPE_FAIL
cd "${0:A:h}/.."
mkdir -p build/logs build
zmodload zsh/datetime
strftime -s stamp '%Y%m%d-%H%M%S' $EPOCHSECONDS
name="${1:-all}"; (( $# > 1 )) && name="$1+$(( $# - 1 ))"
log="build/logs/ui-test-$name-$stamp.log"
deadline=$(( EPOCHSECONDS + ${UITEST_WAIT_MIN:-60} * 60 ))

while :; do
  while tart list 2>/dev/null | grep -q 'switchyard-uitest-[0-9p]'; do
    (( EPOCHSECONDS > deadline )) && { print "WAIT: VM slot never freed — $log"; exit 75; }
    sleep 30
  done
  ./scripts/run-ui-tests-vm.sh "$@" > "$log" 2>&1
  rc=$?
  if grep -qE 'Memory request not fulfilled|need at least 20 GiB|guest not reachable' "$log"; then
    (( EPOCHSECONDS > deadline )) && { print "WAIT: host short of disk/memory for ${UITEST_WAIT_MIN:-60} min — $log"; exit 75; }
    sleep 90
    continue
  fi
  break
done

passed=$(grep -E "^Test Case '.*' passed" "$log" | grep -v SmokeUITests | sed -E "s/.*SwitchyardUITests\.([A-Za-z0-9]+) .*/\1/" | sort -u)
failed=$(grep -E "^Test Case '.*' failed" "$log" | sed -E "s/.*SwitchyardUITests\.([A-Za-z0-9]+) .*/\1/" | sort -u)
np=$(print -n "$passed" | grep -c . || true)
nf=$(print -n "$failed" | grep -c . || true)

if (( nf > 0 )) || (( rc != 0 && np > 0 )); then
  print "FAIL: $nf class(es) failed, $np passed (exit $rc) — $log"
  print -r -- "$failed" | sed 's/^/  ✘ /'
  grep -E 'error: -\[' "$log" | head -10 | sed -E 's/.*error: //' || true
  rerun=( ${(f)failed} ); rerun=( ${rerun:#SmokeUITests} )
  (( ${#rerun} > 0 )) && print -r -- "  rerun: scripts/ui-test.sh ${rerun[*]}"
  exit 1
fi
if (( np == 0 )); then
  print "FAIL: no spike class ran for '$*' (exit $rc) — $log"
  exit 2
fi
print "PASS: $np spike class(es) — $log"
print -r -- "$passed" | sed 's/^/  ✔ /'
exit 0
