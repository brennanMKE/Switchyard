#!/bin/zsh
# test-uitest-select.sh — #0677: what run-ui-tests-vm.sh selects and keeps,
# checked without a VM. Loads the spike table and the pure helpers out of the
# script (its top level boots a VM, so it is not run) and checks each one.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/run-ui-tests-vm.sh"
eval "$(sed -n '/^typeset -ga UITEST_SPIKES=(/,/^)/p; /^uitest_select() {/,/^}/p; /^uitest_wants_launch() {/,/^}/p; /^uitest_keep_bundle() {/,/^}/p; /^uitest_plan() {/,/^}/p; /^uitest_unreported() {/,/^}/p' "$SCRIPT")"
(( $+functions[uitest_select] && $+functions[uitest_wants_launch] && $+functions[uitest_keep_bundle] \
   && $+functions[uitest_plan] && $+functions[uitest_unreported] )) \
  || { print -r -- "SELECT TEST FAILED: could not load the helpers from $SCRIPT"; exit 1; }

failures=0
check() {   # check <description> <actual> <expected>
  if [[ "$2" == "$3" ]]; then print -r -- "  ok   $1"; else print -r -- "  FAIL $1: got '$2', expected '$3'"; failures=$(( failures + 1 )); fi
}
count() { print -rn -- "$1" | grep -c . || true; }
rc_of() { "$@" && print 0 || print 1; }

all="$(uitest_select)"
check "no selector selects every table row" "$(count "$all")" "${#UITEST_SPIKES}"
check "no selector selects 106 classes" "$(count "$all")" 106
check "the first row is 0382" "${${(f)all}[1]}" "spike-0382 Spike0382ContextKeysUITests"
check "no selector never adds a tour" "$(print -r -- "$all" | grep -c tour || true)" 0
check "every label is unique" "$(print -r -- "$all" | awk '{print $1}' | sort | uniq -d | grep -c . || true)" 0
check "every class is unique" "$(print -r -- "$all" | awk '{print $2}' | sort | uniq -d | grep -c . || true)" 0
check "history selects 33" "$(count "$(uitest_select history)")" 33
check "map selects 11" "$(count "$(uitest_select map)")" 11
check "changes selects 2" "$(count "$(uitest_select changes)")" 2
check "an issue number selects both its classes, suffixed" "$(uitest_select 0435)" \
  $'spike-0435-launch-argument Spike0435LaunchArgumentOpenUITests\nspike-0435-plain Spike0435PlainLaunchOpenUITests'
check "a class name selects that class" "$(uitest_select Spike0640AdaptiveColoursDarkUITests)" "spike-0640-dark Spike0640AdaptiveColoursDarkUITests"
check "a label selects that class" "$(uitest_select spike-0640-dark)" "spike-0640-dark Spike0640AdaptiveColoursDarkUITests"
check "selectors union without duplicates" "$(uitest_select 0606 map Spike0606CommitBubbleLightUITests)" "$(uitest_select map)"
check "two failed classes rerun as two" "$(count "$(uitest_select Spike0382ContextKeysUITests Spike0640AdaptiveColoursDarkUITests)")" 2
check "an unknown selector selects nothing" "$(uitest_select nonsense)" ""
check "launch selects no class" "$(uitest_select launch)" ""
check "tour adds the two Switchyard tours" "$(uitest_select tour)" \
  $'spike-0638-tour-light Spike0638TourLightUITests\nspike-0638-tour-dark Spike0638TourDarkUITests'
check "tour-both adds all four tours" "$(count "$(uitest_select tour-both)")" 4
check "launch smoke with no selector" "$(rc_of uitest_wants_launch)" 0
check "launch smoke when named" "$(rc_of uitest_wants_launch 0382 launch)" 0
check "no launch smoke for a class selector" "$(rc_of uitest_wants_launch 0382)" 1
check "a passing class drops its bundle" "$(rc_of uitest_keep_bundle spike-0382 0)" 1
check "a failing class keeps its bundle" "$(rc_of uitest_keep_bundle spike-0382 65)" 0
check "a passing tour keeps its bundle" "$(rc_of uitest_keep_bundle spike-0638-tour-light 0)" 0
check "a passing GitUp tour keeps its bundle" "$(rc_of uitest_keep_bundle spike-0649-tour-gitup-dark 0)" 0
check "UITEST_KEEP_BUNDLES=1 keeps a passing bundle" "$(UITEST_KEEP_BUNDLES=1 rc_of uitest_keep_bundle spike-0382 0)" 0

# #0681: how the selection is cut into xcodebuild invocations.
plan_of() { local size="$1"; shift; uitest_plan "$size" ${(f)"$(uitest_select "$@")"}; }
check "all 106 classes make 6 batches of at most 20" "$(plan_of 20 | grep -c '^batch ')" 6
check "no per-class invocation without a tour" "$(plan_of 20 | grep -c '^per-class ' || true)" 0
check "the first batch holds 20 classes" "$(( ($(plan_of 20 | head -1 | wc -w) - 1) / 2 ))" 20
check "every class is in exactly one invocation" "$(plan_of 20 | tr ' ' '\n' | grep -c '^Spike')" 106
check "history (33) makes 2 batches" "$(plan_of 20 history | grep -c .)" 2
check "a batch size of 50 makes history one batch" "$(plan_of 50 history | grep -c .)" 1
check "a lone class is a batch of one" "$(plan_of 20 0382)" "batch spike-0382 Spike0382ContextKeysUITests"
check "tours run per class, after the batch" "$(plan_of 20 0382 tour)" \
  $'batch spike-0382 Spike0382ContextKeysUITests\nper-class spike-0638-tour-light Spike0638TourLightUITests\nper-class spike-0638-tour-dark Spike0638TourDarkUITests'
check "GitUp tours run per class" "$(plan_of 20 tour-gitup | grep -c '^per-class spike-0649-')" 2
check "UITEST_PER_CLASS=1 runs history per class" "$(UITEST_PER_CLASS=1 plan_of 20 history | grep -c '^per-class ')" 33
check "UITEST_PER_CLASS=1 makes no batch" "$(UITEST_PER_CLASS=1 plan_of 20 history | grep -c '^batch ' || true)" 0
reported=$'Test Case \'-[SwitchyardUITests.Spike0382ContextKeysUITests testA]\' passed (1.0 seconds).'
check "a reported class is not flagged" "$(uitest_unreported "$reported" Spike0382ContextKeysUITests)" ""
check "an unreported class gets a failed Test Case line" "$(uitest_unreported "$reported" Spike0382ContextKeysUITests Spike0383ArrowsUITests)" \
  "Test Case '-[SwitchyardUITests.Spike0383ArrowsUITests notRun]' failed (0.000 seconds). (#0681: no result in its batch)"
check "a class name that prefixes another is not satisfied by it" \
  "$(uitest_unreported $'Test Case \'-[SwitchyardUITests.Spike0435LaunchArgumentOpenUITestsX t]\' passed' Spike0435LaunchArgumentOpenUITests | grep -c notRun)" 1
check "a batch log with no result flags every class" "$(uitest_unreported '** TEST EXECUTE FAILED **' A B C | grep -c notRun)" 3

# #0681: guest-uitest.sh arm writes the script BatchReset.swift runs. Checked
# on a copy aimed at the scratch directory -- never run (it quits apps).
WORK="${SCRIPT:h:h}/build/test-uitest-select-$$"
mkdir -p "$WORK"
sed "s|^ARMED=.*|ARMED=\"$WORK/armed.zsh\"|" "${SCRIPT:h}/uitest-fixtures/guest-uitest.sh" > "$WORK/guest-uitest.sh"
zsh "$WORK/guest-uitest.sh" arm /Users/admin/uitest-fixture-repo '/Users/admin/a b'
check "arm writes one exec line of reset-between with the paths quoted" "$(cat "$WORK/armed.zsh")" \
  "exec /bin/zsh $WORK/guest-uitest.sh reset-between /Users/admin/uitest-fixture-repo /Users/admin/a\\ b"
check "the armed script parses" "$(zsh -n "$WORK/armed.zsh" && print ok)" ok
armed_path="$(sed -n 's/^ARMED="\(.*\)"$/\1/p' "${SCRIPT:h}/uitest-fixtures/guest-uitest.sh")"
check "BatchReset.swift reads the same path guest-uitest.sh writes" \
  "$(grep -cF "static let armedScript = \"$armed_path\"" "${SCRIPT:h:h}/SwitchyardUITests/BatchReset.swift")" 1
zsh "$WORK/guest-uitest.sh" disarm
check "disarm removes it" "$([[ -e "$WORK/armed.zsh" ]] && print present || print gone)" gone
rm -rf "$WORK"

if (( failures == 0 )); then
  print -r -- "SELECT TEST PASSED (45 checks: selection, launch smoke, bundle retention, batching, unreported classes, arm)"
else
  print -r -- "SELECT TEST FAILED ($failures checks)"
  exit 1
fi
