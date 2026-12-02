#!/bin/zsh
# screenshot-tour-vm.sh — the screenshot tour, in Light and in Dark, in the VM
# (#0638, guide §11 decision 50).
#
# Usage: scripts/screenshot-tour-vm.sh [--app switchyard|gitup|both]
#                                      [--repo <path>] [--dry-run] [<output-dir>]
#
#   --app       which app to photograph (#0649); default switchyard.
#               gitup installs $GITUP_APP (default /Applications/GitUp.app)
#               in the guest and tours it on the same fixture repository.
#   --repo      the repository to tour; default $HOME/Developer/brennanMKE/Batty
#               (it is cloned onto the read-only export, never touched)
#   --dry-run   print the plan (filter, spikes, bundles, destinations,
#               screens) and exit 0 without touching a VM
#   output-dir  default build/screenshot-tour/<YYYY-MM-DD>
#
# Runs `scripts/run-ui-tests-vm.sh tour|tour-gitup|tour-both` — one fresh
# clone per app and appearance, the same clone/boot/cleanup machinery as
# every spike — then exports each result bundle's attachments and writes
# <output-dir>/{light,dark}/NN-name.png (Switchyard, TOUR_SCREENS) and
# <output-dir>/{gitup-light,gitup-dark}/NN-name.png (GitUp, GITUP_SCREENS:
# the subset GitUp has, under the same names, so equal file names are the
# same screen). Exit 0 only when the UI run passed AND every destination has
# exactly its PNGs. Screenshots are never committed.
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

# #0649: the screens GitUp has, named after the Switchyard screen each one
# is compared with. Keep in sync with Spike0649GitUpTourSupport.Screen in
# SwitchyardUITests/0649GitUpTourUITests.swift. GitUp has no file history,
# blame, stash sheet, changes window or merge alert, so 04, 05, 07, 09 and
# 12 have no GitUp picture.
GITUP_SCREENS=(
  01-map
  02-unstaged-diff
  03-staged-diff-and-composer
  06-sidebar-stashes-and-tags
  08-commit-bubble-and-detail
  10-map-after-fixup
  11-map-after-undo
  13-conflict-header
)

# tour_plan <app>: the run-ui-tests-vm.sh filter on the first line, then one
# `<destination> <spike-label> <screens-array-name>` line per run.
tour_plan() {
  case "$1" in
    switchyard) print -r -- tour ;;
    gitup) print -r -- tour-gitup ;;
    both) print -r -- tour-both ;;
    *) return 1 ;;
  esac
  if [[ "$1" != gitup ]]; then
    print -r -- "light spike-0638-tour-light TOUR_SCREENS"
    print -r -- "dark spike-0638-tour-dark TOUR_SCREENS"
  fi
  if [[ "$1" != switchyard ]]; then
    print -r -- "gitup-light spike-0649-tour-gitup-light GITUP_SCREENS"
    print -r -- "gitup-dark spike-0649-tour-gitup-dark GITUP_SCREENS"
  fi
}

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

# tour_missing <dest-dir> [<screens-array-name>]: prints each entry of the
# named array (default TOUR_SCREENS) with no PNG in <dest-dir>, and each PNG
# there that is not an entry.
tour_missing() {
  local dest="$1" name file
  local -a screens=("${(@P)${2:-TOUR_SCREENS}}")
  for name in $screens; do
    [[ -f "$dest/$name.png" ]] || print -r -- "missing $name.png"
  done
  for file in "$dest"/*.png(N); do
    (( ${screens[(Ie)${${file:t}%.png}]} )) || print -r -- "unexpected ${file:t}"
  done
}

# Sourced by scripts/test-screenshot-tour.sh for the two functions above.
[[ "${SCREENSHOT_TOUR_LIBRARY_ONLY:-}" == 1 ]] && return 0

REPO="$(cd "$(dirname "$0")/.." && pwd)"
TOUR_REPO="$HOME/Developer/brennanMKE/Batty"
TOUR_APP=switchyard
DRY_RUN=0
GITUP_APP="${GITUP_APP:-/Applications/GitUp.app}"
while (( $# )); do
  case "$1" in
    --repo) TOUR_REPO="${2:?--repo needs a path}"; shift 2 ;;
    --app) TOUR_APP="${2:?--app needs switchyard, gitup or both}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -*) print -u2 "!! unknown option $1"; exit 2 ;;
    *) break ;;
  esac
done
OUT="${1:-$REPO/build/screenshot-tour/$(date +%Y-%m-%d)}"
plan=("${(@f)$(tour_plan "$TOUR_APP")}") || { print -u2 "!! --app must be switchyard, gitup or both, not '$TOUR_APP'"; exit 2; }
filter="${plan[1]}"
runs=("${(@)plan[2,-1]}")
git -C "$TOUR_REPO" rev-parse --git-dir >/dev/null 2>&1 || { print -u2 "!! $TOUR_REPO is not a git repository"; exit 2; }
gitup_env=()
if [[ "$TOUR_APP" != switchyard ]]; then
  [[ -f "$GITUP_APP/Contents/Info.plist" ]] || { print -u2 "!! $GITUP_APP is not an app bundle (set GITUP_APP)"; exit 2; }
  gitup_env=(UITEST_GITUP_APP="$GITUP_APP")
fi

RUN_ID="$(date +%Y%m%d-%H%M%S)-$$"

if (( DRY_RUN )); then
  print -r -- "repository: $TOUR_REPO"
  print -r -- "app: $TOUR_APP${gitup_env:+ ($GITUP_APP)}"
  print -r -- "run: UITEST_RUN_ID=$RUN_ID UITEST_TOUR_REPO=$TOUR_REPO ${gitup_env:+$gitup_env }scripts/run-ui-tests-vm.sh $filter"
  for run in $runs; do
    read -r dest label screens <<< "$run"
    print -r -- "$dest: $label → $OUT/$dest (${#${(P)screens}} screens: ${(j: :)${(P)screens}})"
  done
  exit 0
fi

mkdir -p "$REPO/build"
set +e
env UITEST_RUN_ID="$RUN_ID" UITEST_TOUR_REPO="$TOUR_REPO" $gitup_env "$REPO/scripts/run-ui-tests-vm.sh" "$filter"
ui_rc=$?
set -e

rc=$ui_rc
for run in $runs; do
  read -r dest_name label screens <<< "$run"
  bundle="$REPO/build/ui-tests/$RUN_ID/$label/UITests-$label.xcresult"
  dest="$OUT/$dest_name"
  rm -rf "$dest"
  if [[ ! -d "$bundle" ]]; then
    print -r -- "!! no result bundle for $dest_name: $bundle"
    rc=1
    continue
  fi
  attachments="$REPO/build/ui-tests/$RUN_ID/attachments-$dest_name"
  rm -rf "$attachments"
  xcrun xcresulttool export attachments --path "$bundle" --output-path "$attachments" >/dev/null
  count=$(tour_collect "$attachments" "$dest")
  problems="$(tour_missing "$dest" "$screens")"
  print -r -- "==> $dest_name: $count of ${#${(P)screens}} screens in $dest"
  if [[ -n "$problems" ]]; then
    print -r -- "$problems"
    rc=1
  fi
done

print -r -- "==> UI run exit $ui_rc; tour exit $rc"
exit "$rc"
