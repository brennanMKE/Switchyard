#!/bin/zsh
# test-uitest-cleanup.sh — #0460: once run-ui-tests-vm.sh has cloned a VM,
# every way the run can end stops and deletes that clone. No VM: a fake
# `tart` (and fake `vm_stat`/`df`, so the host's memory and disk never
# decide the outcome) sits first on PATH and logs every call; the real
# script runs under `zsh -f` so ~/.zshenv cannot put the real tart back.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$REPO/scripts/run-ui-tests-vm.sh"
WORK="$REPO/build/test-uitest-cleanup-$$"
mkdir -p "$WORK/bin"
# A clone the script failed to stop leaves its fake `tart run` looping (60 s
# at most); kill those too, so the test leaves nothing running.
trap 'pkill -f "$WORK/bin/tart run" 2>/dev/null; [[ -n "${KEEP_WORK:-}" ]] || rm -rf "$WORK"; true' EXIT

cat > "$WORK/bin/tart" <<'FAKE'
#!/bin/zsh -f
print -r -- "tart $*" >> "$FAKE_TART_LOG"
case "$1" in
  list) print "Source Name Disk Size Accessed State"
        print "local switchyard-uitest-golden 140 73 now stopped" ;;
  run)  # Stays up, bounded, until `tart stop` marks this clone stopped.
        for i in {1..120}; do [[ -f "$FAKE_TART_DIR/stopped-$2" ]] && exit 0; sleep 0.5; done ;;
  stop) touch "$FAKE_TART_DIR/stopped-$2" ;;
  exec)
    case "$FAKE_TART_MODE:$*" in
      fixture-fails:*make-map-fixture*) exit 1 ;;
      fixture-hangs:*make-map-fixture*) touch "$FAKE_TART_DIR/started"; sleep 3; exit 0 ;;
      branch-fails:*symbolic-ref*) exit 1 ;;
      tests-fail:*run-class*|tests-fail:*run-batch*) print "** TEST FAILED **"; exit 65 ;;
      # #0681: a batch whose runner dies after its first class.
      batch-crash:*run-batch*)
        w=( ${(z)*} ); classes=( ${w[${w[(i)run-batch]}+5,-1]} )
        print "Test Case '-[SwitchyardUITests.${classes[1]} t]' passed (1.0 seconds)."
        print "** TEST EXECUTE FAILED **"; exit 65 ;;
      *run-batch*)
        w=( ${(z)*} ); classes=( ${w[${w[(i)run-batch]}+5,-1]} )
        for c in $classes; do print "Test Case '-[SwitchyardUITests.$c t]' passed (1.0 seconds)."; done ;;
      # #0677 round 2: the guest refuses a result directory that already
      # exists (guest-uitest.sh run-class); the fake records every one, and a
      # 2nd call into the same directory fails like that refusal.
      dirs:*run-class*)
        d="${${(z)*}[-3]}"
        grep -qxF -- "$d" "$FAKE_TART_DIR/run-class-dirs" 2>/dev/null && { print "run-class: $d already exists"; exit 2; }
        print -r -- "$d" >> "$FAKE_TART_DIR/run-class-dirs"
        print "error: -[SwitchyardUITests.X t] : The app launched but opened no window within 60 s"; exit 65 ;;
      *run-class*) print "Test Case '-[SwitchyardUITests.X t]' passed (1.0 seconds)." ;;
      *symbolic-ref*) print uitest-main ;;
      *"tar -C"*) tar -cf - -T /dev/null ;;
    esac ;;
esac
exit 0
FAKE
print -r -- '#!/bin/zsh -f
print "Pages free: 100000000."; print "Pages inactive: 0."; print "Pages purgeable: 0."' > "$WORK/bin/vm_stat"
print -r -- '#!/bin/zsh -f
print "Filesystem 1024-blocks Used Available"; print "/dev/disk1 999999999 1 104857600"' > "$WORK/bin/df"
# run-ui-tests-vm.sh now resolves the shared golden through `tart-golden`
# (Homelab protocols/tart-golden/PROTOCOL.md) instead of hardcoding a name.
# PATH below is deliberately constrained to these mocks, so the real tool is not
# reachable -- stub it, returning the same name the fake `tart list` advertises
# so every other expectation in this test is unchanged.
print -r -- '#!/bin/zsh -f
print -r -- "switchyard-uitest-golden"' > "$WORK/bin/tart-golden"

chmod +x "$WORK/bin/tart" "$WORK/bin/vm_stat" "$WORK/bin/df" "$WORK/bin/tart-golden"

failures=0
check() {   # check <case> <description> <condition, eval'd>
  if eval "$3"; then print -r -- "  ok   $1: $2"; else print -r -- "  FAIL $1: $2"; failures=$(( failures + 1 )); fi
}

# run_case <mode> <spike-filter> [term] — runs the script, sets RC, LOG, OUT, CLONE.
# UITEST_PER_CLASS / UITEST_BATCH_SIZE pass through from the caller (#0681).
run_case() {
  local mode="$1" filter="$2" term="${3:-}"
  local dir="$WORK/$mode"; mkdir -p "$dir"
  LOG="$dir/tart.log"; OUT="$dir/out"; : > "$LOG"
  UITEST_PER_CLASS="${UITEST_PER_CLASS:-0}" UITEST_BATCH_SIZE="${UITEST_BATCH_SIZE:-20}" \
  FAKE_TART_MODE="$mode" FAKE_TART_LOG="$LOG" FAKE_TART_DIR="$dir" \
    PATH="$WORK/bin:/usr/bin:/bin:/usr/sbin:/sbin" \
    zsh -f "$SCRIPT" "$filter" > "$OUT" 2>&1 &
  local pid=$!
  if [[ -n "$term" ]]; then
    for i in {1..120}; do [[ -f "$dir/started" ]] && break; sleep 0.5; done
    kill -TERM "$pid" 2>/dev/null || true
  fi
  RC=0; wait "$pid" || RC=$?
  CLONE="$(awk '$2 == "clone" { print $4; exit }' "$LOG")"
}

# cleaned <case>: the clone was stopped and deleted exactly once.
cleaned() {
  check "$1" "a clone was created" '[[ -n "$CLONE" ]]'
  check "$1" "clone stopped exactly once" '[[ "$(grep -cx "tart stop $CLONE" "$LOG")" == 1 ]]'
  check "$1" "clone deleted exactly once" '[[ "$(grep -cx "tart delete $CLONE" "$LOG")" == 1 ]]'
}

print -r -- "case 1: a fixture script fails in the guest (errexit inside start_guest)"
run_case fixture-fails launch
check fixture-fails "script exits non-zero (rc=$RC)" '(( RC != 0 ))'
cleaned fixture-fails

print -r -- "case 2: a substitution fails in the guest (errexit inside \$(...) in start_guest)"
run_case branch-fails launch
check branch-fails "script exits non-zero (rc=$RC)" '(( RC != 0 ))'
cleaned branch-fails

print -r -- "case 3: the run is sent SIGTERM while a clone is up"
run_case fixture-hangs launch term
check fixture-hangs "script exits 143 (rc=$RC)" '(( RC == 143 ))'
cleaned fixture-hangs

print -r -- "case 4: xcodebuild fails inside run_batch's set +e window"
run_case tests-fail 0382
check tests-fail "script exits with xcodebuild's 65 (rc=$RC)" '(( RC == 65 ))'
check tests-fail "the run reached its RESULT summary" 'grep -qF "RESULT: TEST FAILED (exit 65)" "$OUT"'
cleaned tests-fail

print -r -- "case 5: #0677/#0681 -- every selected class runs in ONE clone, built once, in batches of 20"
run_case one-vm history
check one-vm "script exits 0 (rc=$RC)" '(( RC == 0 ))'
check one-vm "exactly one clone for 41 classes" '[[ "$(grep -c "^tart clone " "$LOG")" == 1 ]]'
check one-vm "exactly one boot" '[[ "$(grep -c "^tart run " "$LOG")" == 1 ]]'
check one-vm "build-for-testing exactly once" '[[ "$(grep -c "build-for-testing" "$LOG")" == 1 ]]'
check one-vm "3 test-without-building runs for 41 classes (20+20+1)" '[[ "$(grep -c "guest-uitest.sh run-batch" "$LOG")" == 3 ]]'
check one-vm "no per-class run, so no SmokeUITests" '! grep -q "guest-uitest.sh run-class" "$LOG"'
check one-vm "a reset and an arm before each batch" '[[ "$(grep -c "guest-uitest.sh reset .* && zsh [^ ]*guest-uitest.sh arm " "$LOG")" == 3 ]]'
check one-vm "every class reported passed once" '[[ "$(grep -c "^Test Case .* passed" "$OUT")" == 41 ]]'
check one-vm "batch results under batch-01..03" '[[ "$(grep -oE "results/batch-0[1-3] " "$LOG" | sort -u | grep -c .)" == 3 ]]'
check one-vm "fixtures generated once" '[[ "$(grep -c "make-map-fixture" "$LOG")" == 1 ]]'
cleaned one-vm

print -r -- "case 5b: #0681 -- UITEST_BATCH_SIZE sets the batch size"
UITEST_BATCH_SIZE=50 run_case size history
check size "one test-without-building for 41 classes" '[[ "$(grep -c "guest-uitest.sh run-batch" "$LOG")" == 1 ]]'
cleaned size

print -r -- "case 5c: #0681 -- a batch that dies after its first class reports every other class failed"
run_case batch-crash changes
check batch-crash "script exits with xcodebuild's 65 (rc=$RC)" '(( RC == 65 ))'
check batch-crash "the first class passed" '[[ "$(grep -c "^Test Case .* passed" "$OUT")" == 1 ]]'
check batch-crash "the other three are reported failed, not run" '[[ "$(grep -c "^Test Case .* notRun.* failed" "$OUT")" == 3 ]]'
cleaned batch-crash

print -r -- "case 6: #0677 round 2 -- UITEST_PER_CLASS=1: a failed class is never retried, never reboots, never reuses a directory"
UITEST_PER_CLASS=1 run_case dirs changes
check dirs "script exits with xcodebuild's 65 (rc=$RC)" '(( RC == 65 ))'
check dirs "still one clone" '[[ "$(grep -c "^tart clone " "$LOG")" == 1 ]]'
check dirs "one boot, no reboot" '[[ "$(grep -c "^tart run $CLONE " "$LOG")" == 1 && "$(grep -c "^tart stop $CLONE" "$LOG")" == 1 ]]'
check dirs "four run-class calls for four classes" '[[ "$(grep -c "guest-uitest.sh run-class" "$LOG")" == 4 ]]'
check dirs "disarmed before each class" '[[ "$(grep -c "guest-uitest.sh disarm && " "$LOG")" == 4 ]]'
check dirs "four distinct result directories" '[[ "$(sort -u "$WORK/dirs/run-class-dirs" | grep -c .)" == 4 ]]'
check dirs "no directory refused" '! grep -qF "already exists" "$OUT"'
check dirs "nothing moved aside in the guest" '! grep -q "attempt1" "$LOG"'
check dirs "clone deleted exactly once" '[[ "$(grep -cx "tart delete $CLONE" "$LOG")" == 1 ]]'

print -r -- "case 7: #0677 -- a selector that matches nothing boots nothing"
run_case none nonsense
check none "script exits 0 (rc=$RC)" '(( RC == 0 ))'
check none "no clone" '! grep -q "^tart clone " "$LOG"'
check none "the RESULT line is still printed" 'grep -qF "RESULT: TEST SUCCEEDED (exit 0)" "$OUT"'

if (( failures == 0 )); then
  print -r -- "CLEANUP TEST PASSED (9 cases: fixture failure, substitution failure, SIGTERM, tolerated test failure, one VM per run in batches, batch size, a batch that dies, one attempt per class, empty selection)"
else
  print -r -- "CLEANUP TEST FAILED ($failures checks)"
  exit 1
fi
