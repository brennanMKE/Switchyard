#!/bin/zsh
# website-hero-vm.sh — the website homepage's hero screenshots, in Light and
# in Dark, in the VM (#0738).
#
# Usage: scripts/website-hero-vm.sh [<output-dir>]
#   output-dir  default build/website-hero/<YYYY-MM-DD-HHMMSS>
#
# Runs `scripts/run-ui-tests-vm.sh hero` on a 1920x1200 pt guest display
# (UITEST_DISPLAY; override it in the environment) — one clone, the usual
# clone/boot/cleanup machinery — then exports each class's `hero-*`
# attachments to <output-dir>/{light,dark}/<variant>.png. Pick a variant and
# copy it to website/assets/screenshots/map-{light,dark}.png by hand: which
# state makes the best picture is a judgement, not a rule. The committed
# pair (#0738) is `a-working-staged`, with the window's rounded corners made
# transparent by scripts/round-window-corners.py.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$REPO/build/website-hero/$(date +%Y-%m-%d-%H%M%S)}"
RUN_ID="$(date +%Y%m%d-%H%M%S)-$$"

mkdir -p "$REPO/build"
set +e
env UITEST_RUN_ID="$RUN_ID" UITEST_DISPLAY="${UITEST_DISPLAY:-1920x1200pt}" "$REPO/scripts/run-ui-tests-vm.sh" hero
ui_rc=$?
set -e

rc=$ui_rc
for appearance in light dark; do
  label="spike-0738-hero-$appearance"
  bundle="$REPO/build/ui-tests/$RUN_ID/$label/UITests-$label.xcresult"
  dest="$OUT/$appearance"
  if [[ ! -d "$bundle" ]]; then
    print -r -- "!! no result bundle for $appearance: $bundle"
    rc=1
    continue
  fi
  attachments="$REPO/build/ui-tests/$RUN_ID/attachments-$appearance"
  rm -rf "$attachments" "$dest"
  mkdir -p "$dest"
  xcrun xcresulttool export attachments --path "$bundle" --output-path "$attachments" >/dev/null
  count=$(/usr/bin/python3 - "$attachments" "$dest" <<'PY'
import json, os, re, shutil, sys
src, dest = sys.argv[1:3]
pattern = re.compile(r"^hero-([a-z0-9-]+)_\d+_[0-9A-Fa-f-]+\.png$")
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
)
  print -r -- "==> $appearance: $count screenshot(s) in $dest"
  (( count > 0 )) || rc=1
done

print -r -- "==> UI run exit $ui_rc; hero exit $rc"
exit "$rc"
