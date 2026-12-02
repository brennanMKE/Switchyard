#!/bin/zsh
# test-screenshot-tour.sh — #0638's attachment collection, checked without a
# VM. Sources scripts/screenshot-tour-vm.sh for tour_collect and tour_missing
# (its top level, which boots VMs, is skipped), feeds tour_collect a fake
# `xcresulttool export attachments` directory, and checks what it writes.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/screenshot-tour-vm.sh"
SCREENSHOT_TOUR_LIBRARY_ONLY=1 source "$SCRIPT"
(( $+functions[tour_collect] && $+functions[tour_missing] )) \
  || { print -r -- "FAIL: could not load tour_collect/tour_missing from $SCRIPT"; exit 1; }

work="$(cd "$(dirname "$0")/.." && pwd)/build/test-screenshot-tour"
rm -rf "$work"
mkdir -p "$work/att"
trap 'rm -rf "$work"' EXIT
failures=0
check() { # <description> <actual> <expected>
  if [[ "$2" == "$3" ]]; then
    print -r -- "ok   $1"
  else
    print -r -- "FAIL $1: got '$2', expected '$3'"
    failures=$(( failures + 1 ))
  fi
}

# Every screen but the last, plus attachments the tour must ignore: an XCTest
# UI snapshot, a hierarchy dump, another spike's named screenshot, and one
# shaped like a screen but without the `tour-` prefix.
entries=()
index=0
for name in ${TOUR_SCREENS[1,-2]}; do
  index=$(( index + 1 ))
  file="F$index.png"
  print -r -- "png $name" > "$work/att/$file"
  entries+=("{\"suggestedHumanReadableName\": \"tour-${name}_0_9FF9D0B9-ED08-4E1A-9738-980EF1A213A$((index % 10)).png\", \"exportedFileName\": \"$file\"}")
done
print -r -- other > "$work/att/O1.png"
print -r -- other > "$work/att/O2.txt"
print -r -- other > "$work/att/O3.png"
print -r -- other > "$work/att/O4.png"
entries+=('{"suggestedHumanReadableName": "UI Snapshot 2026-12-01 at 07.28.39 AM", "exportedFileName": "O1.png"}')
entries+=('{"suggestedHumanReadableName": "App UI hierarchy for co.sstools.Switchyard", "exportedFileName": "O2.txt"}')
entries+=('{"suggestedHumanReadableName": "0614-undid-dark_0_9FF9D0B9-ED08-4E1A-9738-980EF1A213A8.png", "exportedFileName": "O3.png"}')
entries+=('{"suggestedHumanReadableName": "05-blame_0_9FF9D0B9-ED08-4E1A-9738-980EF1A213A9.png", "exportedFileName": "O4.png"}')
print -r -- "[{\"testIdentifier\": \"Spike0638TourLightUITests/testTheTourInLight()\", \"attachments\": [${(j:, :)entries}]}]" \
  > "$work/att/manifest.json"

count=$(tour_collect "$work/att" "$work/out")
check "collects only the tour's attachments" "$count" "$(( ${#TOUR_SCREENS} - 1 ))"
check "names each PNG after its screen" "$(< "$work/out/01-map.png")" "png 01-map"
check "ignores a screen-shaped name without tour-" "$(< "$work/out/05-blame.png")" "png 05-blame"
check "writes nothing else" "$(ls "$work/out" | wc -l | tr -d ' ')" "$(( ${#TOUR_SCREENS} - 1 ))"
check "reports the missing last screen" "$(tour_missing "$work/out")" "missing ${TOUR_SCREENS[-1]}.png"

print -r -- stray > "$work/out/99-stray.png"
print -r -- last > "$work/out/${TOUR_SCREENS[-1]}.png"
check "reports a PNG that is not a screen" "$(tour_missing "$work/out")" "unexpected 99-stray.png"
rm "$work/out/99-stray.png"
check "a complete tour reports nothing" "$(tour_missing "$work/out")" ""

# #0649: GitUp's screens, its plan rows and the dry run.
(( $+functions[tour_plan] )) || { print -r -- "FAIL: could not load tour_plan from $SCRIPT"; exit 1; }
mkdir -p "$work/gitup"
for name in ${GITUP_SCREENS[1,-2]}; do print -r -- png > "$work/gitup/$name.png"; done
gitup_only=(${GITUP_SCREENS:|TOUR_SCREENS})
check "GitUp's screens are named after Switchyard's" "${(j: :)gitup_only}" ""
check "reports GitUp's missing last screen" "$(tour_missing "$work/gitup" GITUP_SCREENS)" "missing ${GITUP_SCREENS[-1]}.png"
print -r -- png > "$work/gitup/05-blame.png"
print -r -- png > "$work/gitup/${GITUP_SCREENS[-1]}.png"
check "a Switchyard-only screen is unexpected for GitUp" "$(tour_missing "$work/gitup" GITUP_SCREENS)" "unexpected 05-blame.png"
check "plans Switchyard alone by default" "$(tour_plan switchyard | tr '\n' '|')" \
  "tour|light spike-0638-tour-light TOUR_SCREENS|dark spike-0638-tour-dark TOUR_SCREENS|"
check "plans GitUp alone" "$(tour_plan gitup | tr '\n' '|')" \
  "tour-gitup|gitup-light spike-0649-tour-gitup-light GITUP_SCREENS|gitup-dark spike-0649-tour-gitup-dark GITUP_SCREENS|"
check "plans both apps as four runs" "$(tour_plan both | sed -n '1p;2,$s/ .*//p' | tr '\n' '|')" "tour-both|light|dark|gitup-light|gitup-dark|"
dry="$(GITUP_APP=/Applications/GitUp.app zsh "$SCRIPT" --app gitup --repo "${SCRIPT:h:h}" --dry-run "$work/dry" 2>&1)" || true
check "the dry run names the GitUp filter" "$(print -r -- "$dry" | grep -c 'run-ui-tests-vm.sh tour-gitup$')" "1"
check "the dry run lists both GitUp destinations" "$(print -r -- "$dry" | grep -c "→ $work/dry/gitup-")" "2"
check "the dry run starts no VM" "$(ls "${SCRIPT:h:h}/build/ui-tests-export" 2>/dev/null | grep -c "$$" || true)" "0"

# #0661: GitUp.app crosses the VM share as a ditto archive -- read from the
# share, a bundle's framework symlinks fail with "Too many levels of symbolic
# links" -- and only the GitUp tour's guests install it.
runner="${SCRIPT:h}/run-ui-tests-vm.sh"
check "the runner archives GitUp onto the export" \
  "$(grep -cF 'ditto -c -k --keepParent "$GITUP_APP" "$EXPORT/apps/GitUp.app.zip"' "$runner")" "1"
check "the guest extracts the archive into /Applications" \
  "$(grep -cF "ditto -x -k '/Volumes/My Shared Files/run/apps/GitUp.app.zip' /Applications &&" "$runner")" "1"
check "only the GitUp tour's guests install GitUp" \
  "$(grep -cF '[[ -n "$GITUP_APP" && "$label" == spike-0649-* ]]' "$runner")" "1"
fw="$work/bundle/Fake.app/Contents/Frameworks/Kit.framework"
mkdir -p "$fw/Versions/A/Resources"
print -r -- binary > "$fw/Versions/A/Kit"
ln -s A "$fw/Versions/Current"
ln -s Versions/Current/Kit "$fw/Kit"
ln -s Versions/Current/Resources "$fw/Resources"
links() { (cd "$1" && find . -type l -exec sh -c 'printf "%s -> %s\n" "$1" "$(readlink "$1")"' _ {} \; | sort) }
ditto -c -k --keepParent "$work/bundle/Fake.app" "$work/Fake.app.zip"
mkdir -p "$work/guest"
ditto -x -k "$work/Fake.app.zip" "$work/guest"
check "the archive keeps a framework's three symlinks" "$(links "$work/guest/Fake.app" | wc -l | tr -d ' ')" "3"
check "each symlink extracts with its target" "$(links "$work/guest/Fake.app")" "$(links "$work/bundle/Fake.app")"

if (( failures )); then
  print -r -- "test-screenshot-tour: $failures FAILED"
  exit 1
fi
print -r -- "test-screenshot-tour: all passed"
