#!/bin/zsh
# screenshot-tour-vm.sh — the screenshot tour, in Light and in Dark, in the VM
# (#0638, guide §11 decision 50).
#
# Usage: scripts/screenshot-tour-vm.sh [--repo <path>] [<output-dir>]
#
#   --repo      the repository to tour; default $HOME/Developer/brennanMKE/Batty
#               (it is cloned onto the read-only export, never touched)
#   output-dir  default build/screenshot-tour/<YYYY-MM-DD>
#
# Runs `scripts/run-ui-tests-vm.sh tour` — one fresh clone per appearance,
# the same clone/boot/cleanup machinery as every spike — then exports each
# result bundle's attachments and writes <output-dir>/{light,dark}/NN-name.png,
# one per entry in TOUR_SCREENS. Exit 0 only when the UI run passed AND both
# appearances have exactly those PNGs. Screenshots are never committed.
set -euo pipefail

# The screens, in order. Keep in sync with Spike0638TourSupport.Screen in
# SwitchyardUITests/0638ScreenshotTourUITests.swift: each test attachment is
# named `tour-<entry>`.
TOUR_SCREENS=(
  01-map
  02-unstaged-diff
  03-staged-diff-and-composer
  04-file-history
  05-blame
  06-sidebar-stashes-and-tags
  07-stash-sheet
  08-commit-bubble-and-detail
  09-commit-changes-window
  10-map-after-fixup
  11-map-after-undo
  12-conflict-alert
  13-conflict-header
)

# tour_collect <attachments-dir> <dest-dir>: copies every `tour-NN-name`
# attachment listed in <attachments-dir>/manifest.json (the layout
# `xcresulttool export attachments` writes, measured on Xcode 27: the human
# name is `<attachment name>_<n>_<UUID>.png`) to <dest-dir>/NN-name.png and
# prints how many it wrote.
tour_collect() {
  local attachments="$1" dest="$2"
  mkdir -p "$dest"
  /usr/bin/python3 - "$attachments" "$dest" <<'PY'
import json, os, re, shutil, sys
src, dest = sys.argv[1:3]
pattern = re.compile(r"^tour-(\d\d-[a-z0-9-]+)_\d+_[0-9A-Fa-f-]+\.png$")
written = 0
for test in json.load(open(os.path.join(src, "manifest.json"))):
    for attachment in test.get("attachments", []):
        match = pattern.match(attachment.get("suggestedHumanReadableName", ""))
        if match:
            shutil.copyfile(os.path.join(src, attachment["exportedFileName"]),
                            os.path.join(dest, match.group(1) + ".png"))
            written += 1
print(written)
PY
}

# tour_missing <dest-dir>: prints each TOUR_SCREENS entry with no PNG in
# <dest-dir>, and each PNG there that is not an entry.
tour_missing() {
  local dest="$1" name file
  for name in $TOUR_SCREENS; do
    [[ -f "$dest/$name.png" ]] || print -r -- "missing $name.png"
  done
  for file in "$dest"/*.png(N); do
    (( ${TOUR_SCREENS[(Ie)${${file:t}%.png}]} )) || print -r -- "unexpected ${file:t}"
  done
}

# Sourced by scripts/test-screenshot-tour.sh for the two functions above.
[[ "${SCREENSHOT_TOUR_LIBRARY_ONLY:-}" == 1 ]] && return 0

REPO="$(cd "$(dirname "$0")/.." && pwd)"
TOUR_REPO="$HOME/Developer/brennanMKE/Batty"
if [[ "${1:-}" == --repo ]]; then
  TOUR_REPO="${2:?--repo needs a path}"
  shift 2
fi
OUT="${1:-$REPO/build/screenshot-tour/$(date +%Y-%m-%d)}"
[[ -d "$TOUR_REPO/.git" || -f "$TOUR_REPO/HEAD" ]] || { print -u2 "!! $TOUR_REPO is not a git repository"; exit 2; }

RUN_ID="$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$REPO/build"
set +e
UITEST_RUN_ID="$RUN_ID" UITEST_TOUR_REPO="$TOUR_REPO" "$REPO/scripts/run-ui-tests-vm.sh" tour
ui_rc=$?
set -e

rc=$ui_rc
for appearance in light dark; do
  bundle="$REPO/build/ui-tests/$RUN_ID/spike-0638-tour-$appearance/UITests-spike-0638-tour-$appearance.xcresult"
  dest="$OUT/$appearance"
  rm -rf "$dest"
  if [[ ! -d "$bundle" ]]; then
    print -r -- "!! no result bundle for $appearance: $bundle"
    rc=1
    continue
  fi
  attachments="$REPO/build/ui-tests/$RUN_ID/attachments-$appearance"
  rm -rf "$attachments"
  xcrun xcresulttool export attachments --path "$bundle" --output-path "$attachments" >/dev/null
  count=$(tour_collect "$attachments" "$dest")
  problems="$(tour_missing "$dest")"
  print -r -- "==> $appearance: $count of ${#TOUR_SCREENS} screens in $dest"
  if [[ -n "$problems" ]]; then
    print -r -- "$problems"
    rc=1
  fi
done

print -r -- "==> UI run exit $ui_rc; tour exit $rc"
exit "$rc"
