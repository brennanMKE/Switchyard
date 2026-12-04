#!/bin/zsh
# test-uitest-select.sh — #0677: what run-ui-tests-vm.sh selects and keeps,
# checked without a VM. Loads the spike table and the pure helpers out of the
# script (its top level boots a VM, so it is not run) and checks each one.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/run-ui-tests-vm.sh"
eval "$(sed -n '/^typeset -ga UITEST_SPIKES=(/,/^)/p; /^uitest_select() {/,/^}/p; /^uitest_wants_launch() {/,/^}/p; /^uitest_keep_bundle() {/,/^}/p; /^uitest_quirk_signature() {/,/^}/p' "$SCRIPT")"
(( $+functions[uitest_select] && $+functions[uitest_wants_launch] && $+functions[uitest_keep_bundle] && $+functions[uitest_quirk_signature] )) \
  || { print -r -- "SELECT TEST FAILED: could not load the helpers from $SCRIPT"; exit 1; }

failures=0
check() {   # check <description> <actual> <expected>
  if [[ "$2" == "$3" ]]; then print -r -- "  ok   $1"; else print -r -- "  FAIL $1: got '$2', expected '$3'"; failures=$(( failures + 1 )); fi
}
count() { print -rn -- "$1" | grep -c . || true; }
rc_of() { "$@" && print 0 || print 1; }

all="$(uitest_select)"
check "no selector selects every table row" "$(count "$all")" "${#UITEST_SPIKES}"
check "no selector selects 130 classes" "$(count "$all")" 130
check "the first row is 0382" "${${(f)all}[1]}" "spike-0382 Spike0382ContextKeysUITests"
check "no selector never adds a tour" "$(print -r -- "$all" | grep -c tour || true)" 0
check "every label is unique" "$(print -r -- "$all" | awk '{print $1}' | sort | uniq -d | grep -c . || true)" 0
check "every class is unique" "$(print -r -- "$all" | awk '{print $2}' | sort | uniq -d | grep -c . || true)" 0
check "history selects 41" "$(count "$(uitest_select history)")" 41
check "map selects 20" "$(count "$(uitest_select map)")" 20
check "changes selects 4" "$(count "$(uitest_select changes)")" 4
check "an issue number selects both its classes, suffixed" "$(uitest_select 0435)" \
  $'spike-0435-launch-argument Spike0435LaunchArgumentOpenUITests\nspike-0435-plain Spike0435PlainLaunchOpenUITests'
check "a class name selects that class" "$(uitest_select Spike0606CommitBubbleDarkUITests)" "spike-0606-dark Spike0606CommitBubbleDarkUITests"
check "a label selects that class" "$(uitest_select spike-0606-dark)" "spike-0606-dark Spike0606CommitBubbleDarkUITests"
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
no_window="/x/UITestSupport.swift:61: error: -[SwitchyardUITests.Spike0606CommitBubbleDarkUITests testBubble] : XCTAssertTrue failed - The app launched but opened no window within 60 s — its element tree starts with: …"
smoke_failed="Test Case '-[SwitchyardUITests.SmokeUITests testLaunchWithUITestRepositoryShowsFixtureBranch]' failed (31.2 seconds)."
other_failed=$'Test Case \'-[SwitchyardUITests.SmokeUITests testLaunchWithUITestRepositoryShowsFixtureBranch]\' passed (3.7 seconds).\n/x/0382.swift:40: error: -[SwitchyardUITests.Spike0382ContextKeysUITests testX] : XCTAssertEqual failed: ("2") is not equal to ("1")'
check "a no-window failure is the quirk's signature" "$(print -r -- "$no_window" | rc_of uitest_quirk_signature)" 0
check "a failed smoke launch is the quirk's signature" "$(print -r -- "$smoke_failed" | rc_of uitest_quirk_signature)" 0
check "an assertion failure is not" "$(print -r -- "$other_failed" | rc_of uitest_quirk_signature)" 1

if (( failures == 0 )); then
  print -r -- "SELECT TEST PASSED (29 checks: selection, launch smoke, bundle retention, quirk signature)"
else
  print -r -- "SELECT TEST FAILED ($failures checks)"
  exit 1
fi
