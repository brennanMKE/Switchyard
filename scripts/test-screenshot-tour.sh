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

if (( failures )); then
  print -r -- "test-screenshot-tour: $failures FAILED"
  exit 1
fi
print -r -- "test-screenshot-tour: all passed"
