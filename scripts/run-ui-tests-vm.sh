#!/bin/zsh
# run-ui-tests-vm.sh — run Switchyard's UI tests inside a disposable Tart VM.
#
# UI tests never run on cameron's host (docs/ui-test-automation-vm.md,
# AGENTS.md Rule 13); they run in ONE per-run APFS clone of the shared golden
# that is deleted afterwards (#0677: never a clone per spike). The golden image
# is only ever cloned, never run.
#
# Usage: run-ui-tests-vm.sh [selector...]   (see "What to run" at the bottom)
#
# Per run:
#   1. Preflight: Tart present, golden image present, disk free, memory
#      requested through the generic memory-signal protocol when the host is
#      short (the machine's observer frees what it can), and clones left
#      by DEAD runs swept — a clone whose owning run is still alive is never
#      touched (#0424).
#   2. Export a clean snapshot: `git archive HEAD` — never the live working
#      copy. EXCEPTION, visible and loud: when build/uitest-overlay/ exists
#      and is non-empty its tree is copied over the export — that is how a
#      round exercises its own uncommitted work (the reviewer commits after
#      the round). Post-commit runs leave it empty and the export is pure
#      HEAD.
#   3. One tart-lease for the whole run (status logged first), one clone,
#      booted headless and silent with the export mounted read-only.
#   4. In the guest, once: copy the source in, generate every fixture
#      repository (nothing shared read-write, nothing host-live touched) and
#      snapshot them, then `xcodebuild build-for-testing` the
#      'Switchyard UITests' scheme unsigned (`CODE_SIGNING_ALLOWED=NO
#      CODE_SIGNING_REQUIRED=NO`, and `ENABLE_APP_SANDBOX=NO` so the app can
#      read the guest fixtures).
#   5. #0681: the selected classes in batches of up to UITEST_BATCH_SIZE
#      (default 20), one `xcodebuild test-without-building` per batch, with
#      the fixtures restored and the app's saved state cleared before EVERY
#      class by the test runner itself (SwitchyardUITests/BatchReset.swift,
#      armed by guest-uitest.sh). Logs come back to
#      `build/ui-tests/<run-id>/batch-NN/` -- the .xcresult only when the
#      batch failed. Screenshot tours, and every class under
#      UITEST_PER_CLASS=1, run one invocation each as before #0681 (fixture
#      reset, SmokeUITests, the class) in `build/ui-tests/<run-id>/<label>/`.
#      Then the #0434 launch smoke, last.
#   6. Cleanup on EXIT, on any errexit failure and on HUP/INT/TERM (traps —
#      see cleanup_and_exit for why EXIT alone is not enough, #0460): stop
#      and delete the clone, remove the export. SIGKILL skips every trap; the
#      next run's #0424 sweep reclaims that clone.
#
# The export share is read-only on purpose; results come back via `tart exec
# … tar`, not through the share. Run this script in the foreground of a
# shell: a dropped session costs a clone, not a work session.

set -euo pipefail

# ONE shared golden for every project on this host, resolved -- never a literal.
# A hardcoded image name is exactly how seven 68 GB goldens (477 GB) appeared on
# cameron; see Homelab protocols/tart-golden/PROTOCOL.md. `require` asserts the
# Xcode floor and fails in one second, not twenty minutes into a build.
command -v tart-golden >/dev/null 2>&1 || {
  echo "tart-golden not found on PATH (MacRoot Root/bin) -- see Homelab protocols/tart-golden/PROTOCOL.md" >&2
  exit 1
}
GOLDEN="$(tart-golden require --xcode 27.0)"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
GUEST_USER="admin"
GUEST_SRC="/Users/$GUEST_USER/src"
GUEST_RESULTS="/Users/$GUEST_USER/results"
GUEST_FIXTURE="/Users/$GUEST_USER/uitest-fixture-repo"
GUEST_FIXTURE_BRANCH="uitest-main"
GUEST_MAP_FIXTURE="/Users/$GUEST_USER/uitest-map-repo"
GUEST_CHANGES_FIXTURE="/Users/$GUEST_USER/uitest-changes-repo"
GUEST_REMOTE_FIXTURE="/Users/$GUEST_USER/uitest-remote"
GUEST_STASH_FIXTURE="/Users/$GUEST_USER/uitest-stash-repo"
GUEST_SWITCH_FIXTURE="/Users/$GUEST_USER/uitest-switch"
GUEST_BLAME_FIXTURE="/Users/$GUEST_USER/uitest-blame-repo"
GUEST_REMOTES_FIXTURE="/Users/$GUEST_USER/uitest-remotes"
GUEST_DIFFOPTS_FIXTURE="/Users/$GUEST_USER/uitest-diffopts-repo"
GUEST_LARGE_FIXTURE="/Users/$GUEST_USER/uitest-large-repo"
GUEST_COMPOSER_FIXTURE="/Users/$GUEST_USER/uitest-composer-repo"
GUEST_HISTORY_FIXTURE="/Users/$GUEST_USER/uitest-history"
GUEST_FIXUP_FIXTURE="/Users/$GUEST_USER/uitest-fixup-repo"
GUEST_MERGE_FIXTURE="/Users/$GUEST_USER/uitest-merge"
GUEST_EXTERNAL_FIXTURE="/Users/$GUEST_USER/uitest-external-repo"
GUEST_UNSEEN_FIXTURE="/Users/$GUEST_USER/uitest-unseen"
# #0738: the website hero screenshot's repository (make-hero-fixture.sh).
GUEST_HERO_FIXTURE="/Users/$GUEST_USER/uitest-hero"
# #0788: image, SVG and PDF previews (make-images-fixture.sh).
GUEST_IMAGES_FIXTURE="/Users/$GUEST_USER/uitest-images-repo"
# #0789: forty-one files and a 300-line diff in one commit (make-scroll-fixture.sh).
GUEST_SCROLL_FIXTURE="/Users/$GUEST_USER/uitest-scroll-repo"
# #0638: scripts/screenshot-tour-vm.sh picks the run id so it knows where the
# results land; every other caller gets a fresh one.
RUN_ID="${UITEST_RUN_ID:-$(date +%Y%m%d-%H%M%S)-$$}"
# #0638: a repository to tour (scripts/screenshot-tour-vm.sh sets it). When
# set, it is cloned onto the export and every guest builds the tour fixture.
TOUR_REPO="${UITEST_TOUR_REPO:-}"
GUEST_TOUR_DIR="/Users/$GUEST_USER/tour"
# #0649: an installed GitUp.app to photograph on the same tour repository
# (scripts/screenshot-tour-vm.sh --app gitup|both sets it). When set, the
# app is archived onto the export and installed in the GitUp tour's guests
# (#0661). GitUp is GPLv3: only its shipped binary is run, never its source.
GITUP_APP="${UITEST_GITUP_APP:-}"
# #0738: a display for the clone (`tart set --display`, e.g. 1920x1200pt) --
# scripts/website-hero-vm.sh sets it so a hero-sized window fits. Unset keeps
# the golden's own display.
DISPLAY_SIZE="${UITEST_DISPLAY:-}"
# Selectors (#0677: any number, the union runs) -- see "What to run" below.
SELECTORS=( "$@" )
CLONE=""
# Scratch lives under the worktree's build/ (gitignored), never /tmp.
EXPORT="$REPO/build/ui-tests-export/$RUN_ID"
RESULTS_DIR="$REPO/build/ui-tests/$RUN_ID"
OVERLAY_DIR="$REPO/build/uitest-overlay"
BOOT_TIMEOUT_SECS=120

log()  { print -r -- "==> $*"; }
fail() { print -r -- "!! $*" >&2; exit 1; }

typeset -g CLEANED_UP=0

cleanup() {
  local rc=${1:-$?}
  (( CLEANED_UP )) && return 0
  CLEANED_UP=1
  trap - EXIT ZERR INT TERM HUP
  set +e
  log "Cleaning up (exit $rc)"
  # Release the run's one lease. Not fatal if missed: leases are
  # pid-stamped and the next acquire prunes ours.
  if [[ -n "${LEASE_ID:-}" ]]; then
    tart-lease release --id "$LEASE_ID" 2>/dev/null || true
    LEASE_ID=""
  fi
  # memory-signal release: tell the observer this run is done with any
  # memory it freed. Best effort — never affects the exit code.
  if [[ -n "${MEMORY_REQUEST_ID:-}" ]]; then
    /usr/bin/python3 - "${MEMORY_COORD_DIR:-}" "$MEMORY_REQUEST_ID" <<'PY' 2>/dev/null || true
import json, os, sys, datetime
dir, rid = sys.argv[1:3]
if not dir:
    raise SystemExit(0)
os.makedirs(os.path.join(dir, "release"), exist_ok=True)
doc = {"id": rid, "released": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")}
with open(os.path.join(dir, "release", rid + ".json"), "w") as f:
    json.dump(doc, f, indent=2)
PY
  fi
  if [[ -n "$CLONE" ]]; then
    tart stop "$CLONE" >/dev/null 2>&1 || true
    tart delete "$CLONE" >/dev/null 2>&1 || true
  fi
  rm -rf "$EXPORT"
}

# #0460: zsh 5.9 does NOT run the EXIT trap when errexit fires inside a
# function, nor when a trap handler calls `exit` while a function is running
# (measured: `f(){ false; }; f` under `set -e` exits 1 with the EXIT trap
# silent). The clone lives inside start_guest/run_class/run_launch_smoke, so
# the EXIT trap alone leaked the clone on any failing guest command. Errors
# and signals therefore clean up explicitly and then exit.
cleanup_and_exit() {
  local rc=$1
  # A failing command inside $(...) runs this in the subshell: leave the clone
  # to the parent, which fails on the substitution's status next.
  (( ZSH_SUBSHELL == 0 )) || exit "$rc"
  cleanup "$rc"
  exit "$rc"
}
# ZERR fires on every non-zero status, including inside the deliberate
# `set +e` windows around xcodebuild — those must fall through untouched.
on_zerr() {
  local rc=$?
  [[ -o errexit ]] || return "$rc"
  cleanup_and_exit "$rc"
}
trap cleanup EXIT
trap on_zerr ZERR
trap 'cleanup_and_exit 129' HUP
trap 'cleanup_and_exit 130' INT
trap 'cleanup_and_exit 143' TERM

# --- Preflight -------------------------------------------------------------

command -v tart >/dev/null || fail "Tart is not installed (brew install cirruslabs/cli/tart)"
tart list | grep -q "$GOLDEN" || fail "Golden image '$GOLDEN' not found"

free_kb=$(df -k / | awk 'NR == 2 { print $4 }')
(( free_kb / 1024 / 1024 >= 20 )) || fail "Only $((free_kb / 1024 / 1024)) GiB free on / — need at least 20 GiB"

# --- Memory (generic memory-signal protocol) -------------------------------
# The guest needs its RAM plus host build headroom. This script states the
# need through the memory-signal protocol and waits for this machine's
# observer to free memory; what the observer does (unload cached AI models,
# drop caches, ask the user) is configured on the machine, never here.
# See PROTOCOL.md in the protocol's home for the wire format.

# Keep in sync with the golden image's memory (`tart set --memory`).
typeset -g GUEST_MEM_MB=12288

memory_available_bytes() {
  local page free inactive purgeable
  page=$(sysctl -n vm.pagesize)
  free=$(vm_stat | awk '/Pages free/ {gsub("\\.","",$3); print $3}')
  inactive=$(vm_stat | awk '/Pages inactive/ {gsub("\\.","",$3); print $3}')
  purgeable=$(vm_stat | awk '/Pages purgeable/ {gsub("\\.","",$3); print $3}')
  print -r -- $(( (free + inactive + purgeable) * page ))
}

# 0 = a live observer owns the spool (heartbeat fresh), 1 = none.
memory_observer_live() {
  local dir hb now mtime
  dir="${MEMORY_COORDINATION_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/memory-coordination}"
  hb="$dir/heartbeat"
  [[ -f "$hb" ]] || return 1
  now=$(date +%s)
  mtime=$(stat -f %m "$hb" 2>/dev/null) || return 1
  (( now - mtime <= 15 ))
}

# Emits a request and polls for ready/failed. 0 ready, 3 failed, 4 timeout
# or no observer. Sets MEMORY_REQUEST_ID for the release in cleanup.
memory_request_and_wait() {
  local need_bytes=$1 reason=$2 timeout=${3:-120}
  local dir id req deadline
  dir="${MEMORY_COORDINATION_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/memory-coordination}"
  id="run-ui-tests-vm-$$-$(date +%s)"
  req="$dir/requests/$id.json"
  MEMORY_REQUEST_ID="$id"
  MEMORY_COORD_DIR="$dir"

  memory_observer_live || { MEMORY_REQUEST_ID=""; return 4; }

  mkdir -p "$dir/requests" "$dir/ready" "$dir/failed" "$dir/release"
  /usr/bin/python3 - "$req" "$id" "$need_bytes" "$reason" "$$" <<'PY'
import json, os, sys, datetime
path, rid, need, reason, pid = sys.argv[1:6]
doc = {
    "id": rid,
    "resource": "memory",
    "bytes": int(need),
    "requester": "run-ui-tests-vm",
    "reason": reason,
    "pid": int(pid),
    "created": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
}
with open(path, "w") as f:
    json.dump(doc, f, indent=2)
    f.write("\n")
PY

  deadline=$(( SECONDS + timeout ))
  while (( SECONDS < deadline )); do
    [[ -f "$dir/ready/$id.json" ]] && return 0
    if [[ -f "$dir/failed/$id.json" ]]; then
      /usr/bin/python3 -c 'import json,sys; print("memory-signal failed:", json.load(open(sys.argv[1])).get("reason","?"))' "$dir/failed/$id.json" >&2
      return 3
    fi
    sleep 2
  done
  return 4
}

need_bytes=$(( (GUEST_MEM_MB + 4096) * 1024 * 1024 ))
avail_bytes=$(memory_available_bytes)
if (( avail_bytes < need_bytes )); then
  log "Host memory short ($(( avail_bytes / 1073741824 )) GiB of $(( need_bytes / 1073741824 )) GiB) — requesting via the memory-signal protocol"
  set +e
  memory_request_and_wait "$need_bytes" "Tart VM UI-test run needs guest RAM plus build headroom" 120
  mem_rc=$?
  set -e
  (( mem_rc == 0 )) || fail "Memory request not fulfilled (rc=$mem_rc). Free memory, or set up a memory-signal observer (MEMORY_COORDINATION_DIR=${MEMORY_COORDINATION_DIR:-$HOME/.local/state/memory-coordination})"
  avail_bytes=$(memory_available_bytes)
  (( avail_bytes >= need_bytes )) || fail "Observer signaled ready but memory is still short ($(( avail_bytes / 1073741824 )) GiB of $(( need_bytes / 1073741824 )) GiB)"
fi

# A SIGKILL (e.g. the OOM above) skips this script's trap, so sweep the
# clones earlier runs left behind — but ONLY those whose owning run is dead.
# Several sessions run this script at once (#0424: a second run's sweep used
# to delete the first run's live clone mid-boot), so a clone's name carries
# its owner: `switchyard-uitest-<YYYYMMDD>-<HHMMSS>-<pid>-<index>`, where
# <pid> is the owning run's `$$` (see start_guest).
#
# A run is alive when `kill -0` reaches its pid AND that process is still
# this script: pids recycle, and a recycled pid must not pin a dead run's
# clone forever. The pre-#0424 name `…-<HHMMSS>-<pid*10+index>` cannot be
# decoded, so such a clone is swept only once it is older than
# UITEST_LEGACY_MAX_AGE_SECS — no clone lives that long (the longest, the
# launch smoke's Debug build, is ~10 minutes). Everything else under
# `switchyard-uitest-` — the golden, a planner's hand-named scratch clone —
# is left alone, and nothing outside that prefix is even looked at, so
# another project's VMs are never candidates.
typeset -g UITEST_LEGACY_MAX_AGE_SECS=10800

# 0 when <pid> is a live run of this script.
uitest_run_is_live() {
  local pid="$1"
  kill -0 "$pid" 2>/dev/null || return 1
  ps -p "$pid" -o command= 2>/dev/null | grep -q 'run-ui-tests-vm'
}

# Reads `tart list` on stdin and prints one line per `switchyard-uitest-*`
# VM: `sweep <name> <why>` or `keep <name> <why>`. Decides only; deletes
# nothing. <now> (epoch seconds) is a parameter so a test can pin it.
uitest_classify_clones() {
  local now="${1:-$(date +%s)}"
  local src name rest born
  while read -r src name rest; do
    [[ "$name" == switchyard-uitest-* ]] || continue
    if [[ "$name" == "$GOLDEN" || "$name" == switchyard-uitest-golden ]]; then
      print -r -- "keep $name golden"
    elif [[ "$name" =~ '^switchyard-uitest-[0-9]{8}-[0-9]{6}-([0-9]+)-[0-9]+$' ]]; then
      if uitest_run_is_live "$match[1]"; then
        print -r -- "keep $name owner-pid-$match[1]-alive"
      else
        print -r -- "sweep $name owner-pid-$match[1]-dead"
      fi
    elif [[ "$name" =~ '^switchyard-uitest-([0-9]{8})-([0-9]{6})-[0-9]+$' ]]; then
      born=$(date -j -f '%Y%m%d%H%M%S' "$match[1]$match[2]" +%s 2>/dev/null) || born="$now"
      if (( now - born > UITEST_LEGACY_MAX_AGE_SECS )); then
        print -r -- "sweep $name legacy-name-older-than-${UITEST_LEGACY_MAX_AGE_SECS}s"
      else
        print -r -- "keep $name legacy-name-too-young-to-judge"
      fi
    else
      print -r -- "keep $name not-a-run-clone"
    fi
  done
}

for verdict_line in ${(f)"$(tart list | uitest_classify_clones)"}; do
  read -r verdict name why <<< "$verdict_line"
  if [[ "$verdict" == sweep && "$name" != "$GOLDEN" ]]; then
    log "Sweeping stale clone: $name ($why)"
    tart stop "$name" >/dev/null 2>&1 || true
    tart delete "$name" >/dev/null 2>&1 || true
  else
    log "Leaving clone alone: $name ($why)"
  fi
done

# --- Export a clean snapshot ----------------------------------------------

mkdir -p "$EXPORT/src"
log "Exporting HEAD to $EXPORT/src"
git -C "$REPO" archive HEAD | tar -x -C "$EXPORT/src"

# Round escape hatch: a round's work is uncommitted until its reviewer
# commits, so the round stages exactly the files it changed/added into
# build/uitest-overlay/ (as a repo-root-shaped tree) and this run builds
# HEAD plus that overlay. Post-commit runs leave it empty and get the pure
# `git archive HEAD` export. Loud so a stale overlay can never pass
# unnoticed.
if [[ -d "$REPO/build/uitest-overlay" ]] && [[ -n "$(ls -A "$REPO/build/uitest-overlay" 2>/dev/null)" ]]; then
  log "WARNING: overlaying build/uitest-overlay over the archived export (uncommitted round work)"
  rsync -a "$REPO/build/uitest-overlay/" "$EXPORT/src/"
fi

# #0638: the tour repository, cloned without a checkout (the guest checks it
# out with every filter off — it has no git-lfs) and without hardlinks, so
# nothing on the export shares an inode with the live repository.
if [[ -n "$TOUR_REPO" ]]; then
  [[ -d "$TOUR_REPO" ]] || fail "UITEST_TOUR_REPO '$TOUR_REPO' is not a directory"
  log "Cloning the tour repository $TOUR_REPO onto the export"
  git clone -q --no-local --no-checkout "$TOUR_REPO" "$EXPORT/tour/${TOUR_REPO:t}"
fi

# #0649: the GitUp.app the tour photographs, so the guest can install it.
# #0661: as a zip archive, not a bundle. The guest reads the export over the
# VM's directory share, and there every framework symlink
# (Versions/Current, Resources, …) fails with "Too many levels of symbolic
# links", so `ditto` from the share aborted the run. An archive is one
# regular file; `ditto -c -k --keepParent` keeps the symlinks and the
# signature inside it (measured on the host: the extracted copy has the same
# 9 symlinks and passes `codesign --verify --deep --strict`).
if [[ -n "$GITUP_APP" ]]; then
  [[ -d "$GITUP_APP" ]] || fail "UITEST_GITUP_APP '$GITUP_APP' is not an app bundle"
  log "Archiving $GITUP_APP onto the export"
  mkdir -p "$EXPORT/apps"
  ditto -c -k --keepParent "$GITUP_APP" "$EXPORT/apps/GitUp.app.zip"
fi

# --- One VM for the whole run (#0677) --------------------------------------
#
# Until #0677 every spike got its own clone: lease, clone, boot, copy source,
# generate every fixture, build, test, delete -- 131 VMs and 4h00m for 55.5
# minutes of XCUITest (build/logs/ui-test-all-20261202-083350.log), with the
# lease released and re-taken between spikes so no other project got the slot.
# Now a run takes ONE lease and ONE clone: boot once, copy the source once,
# generate the fixtures once and APFS-clone them into a pristine copy, build
# the app and the UI-test bundle once (`build-for-testing`), then for each
# selected class: restore the pristine fixtures and clear the app's saved
# state in the guest, and run `xcodebuild test-without-building` for that
# class alone. The guest side is scripts/uitest-fixtures/guest-uitest.sh.
#
# The launch-count quirk (#0395, UITestSupport.swift): each class runs as its
# own `xcodebuild` invocation with SmokeUITests as launch #1 and the class as
# launch #2. #0677 round 2 measured that a reboot does NOT reset the quirk (the
# first session after each of two reboots failed at launch #1), so nothing here
# reboots: the guest reset before every class (guest-uitest.sh reset) is what
# makes each class start like a fresh clone, and every class gets exactly one
# attempt with its own result directory.
#
# #0681: the quirk was AppKit restored state, and the reset's
# ApplePersistenceIgnoreState ended it (measured 2026-12-04: 10 classes, one
# invocation, no smoke, 10 windows). So classes now run in batches with no
# SmokeUITests, and the reset moved into the test runner: BatchReset.swift
# runs guest-uitest.sh reset-between before every class. UITEST_PER_CLASS=1
# brings back one invocation per class (with the smoke) for bisecting a
# leak between classes.

typeset -g TEST_RC=0
typeset -g CLONE=""
typeset -g LEASE_ID=""
typeset -g BOOTS=0
typeset -g GUEST_APPEARANCE=light
typeset -g GITUP_INSTALLED=0
GUEST_DD="$GUEST_SRC/build/uitest-dd"
GUEST_HELPER="$GUEST_SRC/scripts/uitest-fixtures/guest-uitest.sh"
# Every path a spike can change; snapshotted once, restored before each class.
GUEST_FIXTURE_PATHS=(
  $GUEST_FIXTURE $GUEST_MAP_FIXTURE $GUEST_CHANGES_FIXTURE $GUEST_REMOTE_FIXTURE
  $GUEST_STASH_FIXTURE $GUEST_SWITCH_FIXTURE $GUEST_BLAME_FIXTURE $GUEST_REMOTES_FIXTURE
  $GUEST_DIFFOPTS_FIXTURE $GUEST_LARGE_FIXTURE $GUEST_COMPOSER_FIXTURE
  $GUEST_COMPOSER_FIXTURE-template.txt $GUEST_HISTORY_FIXTURE $GUEST_FIXUP_FIXTURE
  $GUEST_MERGE_FIXTURE $GUEST_EXTERNAL_FIXTURE $GUEST_UNSEEN_FIXTURE $GUEST_TOUR_DIR
  $GUEST_HERO_FIXTURE $GUEST_IMAGES_FIXTURE $GUEST_SCROLL_FIXTURE
)

# The spike table: `<issue> <class> <label suffix or -> <group or ->`, in run
# order. A selector picks a row by issue number, group, class name or label
# (`spike-<issue>[-<suffix>]`). Two classes under one issue number need a
# suffix so their results stay apart (#0435). Add a new spike here.
typeset -ga UITEST_SPIKES=(
  "0382 Spike0382ContextKeysUITests - -"
  "0383 Spike0383ArrowsUITests - -"
  "0385 Spike0385AlertLiveUpdateUITests - -"
  "0386 Spike0386SectionsCollapseUITests - -"
  "0401 Spike0401SidebarBranchFocusUITests - -"
  "0400 Spike0400GraphScreenshotUITests - -"
  "0406 Spike0406CommitChangesWindowUITests - -"
  "0403 Spike0403DetailWithoutDiffUITests - -"
  "0402 Spike0402FilterHighlightsGraphUITests - -"
  "0416 Spike0416OpenShowsRepositoryUITests - -"
  "0417 Spike0417RepositoryTabsUITests - -"
  "0427 Spike0427BranchMapFoldUITests - -"
  "0609 Spike0609UnfoldNeighboursUITests - -"
  "0429 Spike0429BranchMapRecencyUITests - -"
  "0430 Spike0430BranchMapMergedUITests - -"
  "0435 Spike0435LaunchArgumentOpenUITests launch-argument -"
  "0435 Spike0435PlainLaunchOpenUITests plain -"
  "0448 Spike0448UndoReachesJournalUITests - -"
  "0443 Spike0443ChangesListUITests - -"
  "0444 Spike0444StageHunkUITests - -"
  "0445 Spike0445CommitUITests - -"
  "0446 Spike0446WorkingChangesRowUITests - -"
  "0447 Spike0447RefreshOnActivateUITests - -"
  "0457 Spike0457FetchPullUITests fetch-pull -"
  "0457 Spike0457PullRefusedUITests refused -"
  "0458 Spike0458CancelPushUITests - -"
  "0459 Spike0459PushUITests - -"
  "0466 Spike0466AmendUITests amend -"
  "0466 Spike0466AmendPushedUITests pushed -"
  "0471 Spike0471DiscardFilesUITests - -"
  "0472 Spike0472DiscardHunkUITests - -"
  "0480 Spike0480StageLinesUITests - -"
  "0494 Spike0494StashChangesUITests - -"
  "0496 Spike0496StashListUITests - -"
  "0512 Spike0512SwitchBranchUITests - -"
  "0520 Spike0520FileHistoryBlameUITests - -"
  "0525 Spike0525HistorySearchUITests - -"
  "0533 Spike0533RemoteManagementUITests - -"
  "0542 Spike0542DiffOptionsUITests - -"
  "0555 Spike0555LargeHistoryUITests - -"
  "0556 Spike0556MatchStepUITests - -"
  "0557 Spike0557MapArrowsUITests - -"
  "0568 Spike0568ComposerUITests composer -"
  "0568 Spike0568DraftKeptUITests draft -"
  "0570 Spike0570UndoAfterCommitUITests - -"
  "0571 Spike0571SidebarStatusUITests - -"
  "0572 Spike0572StagedSelectionUITests - -"
  "0574 Spike0574HeaderAndDiffLayoutUITests - -"
  "0573 Spike0573RecoverWindowUITests - -"
  "0578 Spike0578MergeFastForwardableUITests ff history"
  "0578 Spike0578MergeDivergedUITests diverged history"
  "0582 Spike0582FixupWithParentUITests - history"
  "0591 Spike0591GitAssertionsUITests - history"
  "0592 Spike0592MergeFastForwardableUITests ff history"
  "0592 Spike0592MergeDivergedUITests diverged history"
  "0592 Spike0592MergeConflictUITests conflict history"
  "0593 Spike0593RebaseOntoUITests clean history"
  "0593 Spike0593RebaseConflictUITests conflict history"
  "0594 Spike0594CherryPickUITests cherry-pick history"
  "0594 Spike0594RevertUITests revert history"
  "0595 Spike0595SquashUITests squash history"
  "0595 Spike0595FixupTipUITests fixup history"
  "0596 Spike0596SwapWithParentUITests swap-parent history"
  "0596 Spike0596SwapWithChildUITests swap-child history"
  "0596 Spike0596DeleteUITests delete history"
  "0597 Spike0597EditMessageUITests edit-message history"
  "0597 Spike0597SplitUITests split history"
  "0598 Spike0598SetBranchTipUITests set-tip history"
  "0598 Spike0598CreateBranchAndTagUITests refs history"
  "0604 Spike0604DisabledReasonUITests - history"
  "0606 Spike0606CommitBubbleLightUITests light map"
  "0613 Spike0613ToolbarUndoLightUITests light history"
  "0623 Spike0623UndoListLightUITests light history"
  "0624 Spike0624UndoPreviewLightUITests light history"
  "0625 Spike0625UndoRefusalLightUITests light history"
  "0650 Spike0650StashAndUndoLightUITests light history"
  "0615 Spike0615BubbleFixupLightUITests bubble history"
  "0615 Spike0615KeyFixupDarkUITests key history"
  "0626 Spike0626FixupPreviewLightUITests light history"
  "0616 Spike0616RepeatFixupMenuLightUITests menu history"
  "0616 Spike0616RepeatFixupKeyDarkUITests key history"
  "0628 Spike0628AbsorbLightUITests light history"
  "0635 Spike0635DiffLegibilityLightUITests light -"
  "0635 Spike0635DiffLegibilityDarkUITests dark -"
  "0607 Spike0607MapArrowsLightUITests light map"
  "0608 Spike0608QuickViewLightUITests light map"
  "0636 Spike0636CommitDetailMetadataLightUITests light -"
  "0634 Spike0634SidebarLightUITests light -"
  "0633 Spike0633ToolbarLightUITests light -"
  "0614 Spike0614StatusLineUndoLightUITests light history"
  "0639 Spike0639DiffTintLightUITests light -"
  "0639 Spike0639DiffTintDarkUITests dark -"
  "0618 Spike0618ContentModeLightUITests light map"
  "0619 Spike0619CommitViewLightUITests light changes"
  "0620 Spike0620CommitButtonLightUITests light changes"
  "0631 Spike0631SearchResultsLightUITests light map"
  "0640 Spike0640AdaptiveColoursLightUITests light map"
  "0640 Spike0640AdaptiveColoursDarkUITests dark map"
  "0731 Spike0731ExternalChangesUITests - -"
  "0730 Spike0730OtherWindowUITests other -"
  "0730 Spike0730EmptyWindowUITests empty -"
  "0730 Spike0730NoWindowUITests none -"
  "0741 Spike0741OpenFromCLIUITests open -"
  "0699 Spike0699ComposerButtonsLightUITests light -"
  "0699 Spike0699ComposerButtonsDarkUITests dark -"
  "0740 Spike0740ToolbarGroupingLightUITests light -"
  "0740 Spike0740ToolbarGroupingDarkUITests dark -"
  "0788 Spike0788DiffPreviewUITests - -"
  "0789 Spike0789CommitChangesScrollUITests - -"
  "0792 Spike0792PaneWidthsUITests - map"
  "0793 Spike0793RestoreRepositoriesUITests - map"
  "0794 Spike0794ToolbarLightUITests light -"
  "0794 Spike0794ToolbarDarkUITests dark -"
)

# uitest_select <selector>...: prints `<label> <class>` for every selected
# spike, once each, in table order. No selector selects every row (never the
# tours). `tour`, `tour-gitup` and `tour-both` add the screenshot tours, which
# run only when named (#0638, #0649). Pure: reads only UITEST_SPIKES.
uitest_select() {
  local entry number class suffix group label sel hit
  for entry in "${UITEST_SPIKES[@]}"; do
    read -r number class suffix group <<< "$entry"
    [[ "$suffix" == - ]] && suffix=""
    [[ "$group" == - ]] && group=""
    label="spike-$number${suffix:+-$suffix}"
    hit=$(( $# == 0 ))
    for sel in "$@"; do
      if [[ "$sel" == "$number" || "$sel" == "$class" || "$sel" == "$label" \
            || ( -n "$group" && "$sel" == "$group" ) ]]; then
        hit=1
      fi
    done
    (( hit )) && print -r -- "$label $class"
  done
  if (( ${@[(Ie)tour]} || ${@[(Ie)tour-both]} )); then
    print -r -- "spike-0638-tour-light Spike0638TourLightUITests"
    print -r -- "spike-0638-tour-dark Spike0638TourDarkUITests"
  fi
  if (( ${@[(Ie)tour-gitup]} || ${@[(Ie)tour-both]} )); then
    print -r -- "spike-0649-tour-gitup-light Spike0649GitUpTourLightUITests"
    print -r -- "spike-0649-tour-gitup-dark Spike0649GitUpTourDarkUITests"
  fi
  # #0738: the website hero screenshots (scripts/website-hero-vm.sh).
  if (( ${@[(Ie)hero]} )); then
    print -r -- "spike-0738-hero-light Spike0738WebsiteHeroLightUITests"
    print -r -- "spike-0738-hero-dark Spike0738WebsiteHeroDarkUITests"
  fi
  return 0
}

# uitest_plan <batch-size> <entry>...: how the selected `<label> <class>`
# entries run (#0681), one line per xcodebuild invocation, in order:
# `per-class <label> <class>` or `batch <label> <class> [<label> <class>]...`.
# Consecutive classes share a batch of at most <batch-size>; a screenshot
# tour (it photographs per class, and the GitUp tour switches the system
# appearance) always runs per class, as does everything under
# UITEST_PER_CLASS=1. Pure: decides only.
uitest_plan() {
  local size="$1" entry label pending=() n=0; shift
  for entry in "$@"; do
    label="${entry%% *}"
    if [[ "${UITEST_PER_CLASS:-0}" == 1 || "$label" == spike-0638-* || "$label" == spike-0649-* || "$label" == spike-0738-* ]]; then
      (( n )) && print -r -- "batch ${pending[*]}"
      pending=() n=0
      print -r -- "per-class $entry"
      continue
    fi
    pending+=( "$entry" ) n=$(( n + 1 ))
    if (( n >= size )); then
      print -r -- "batch ${pending[*]}"
      pending=() n=0
    fi
  done
  (( n )) && print -r -- "batch ${pending[*]}"
  return 0
}

# uitest_unreported <output> <class>...: a failed `Test Case` line for every
# class whose name never appears in a `Test Case` line of <output> -- a batch
# that hung, was killed or crashed past the class (#0681). ui-test.sh counts
# these as failures and puts the class in its rerun line. Pure.
uitest_unreported() {
  local output="$1" class; shift
  for class in "$@"; do
    print -r -- "$output" | grep -qE "^Test Case '-\[SwitchyardUITests\.$class " && continue
    print -r -- "Test Case '-[SwitchyardUITests.$class notRun]' failed (0.000 seconds). (#0681: no result in its batch)"
  done
  return 0
}

# uitest_wants_launch <selector>...: 0 when the #0434 launch smoke runs --
# with no selector, or when one of them is `launch`.
uitest_wants_launch() {
  (( $# == 0 || ${@[(Ie)launch]} ))
}

# uitest_keep_bundle <label> <rc>: 0 when the class's .xcresult is pulled
# and kept -- the class failed, it is a screenshot tour (screenshot-tour-vm.sh
# reads its attachments), or UITEST_KEEP_BUNDLES=1. A passing class keeps
# only its log: build/ui-tests/ had grown to 9.5 GB over 15 runs.
uitest_keep_bundle() {
  local label="$1" rc="$2"
  (( rc != 0 )) && return 0
  [[ "$label" == spike-0638-* || "$label" == spike-0649-* || "$label" == spike-0738-* ]] && return 0
  [[ "${UITEST_KEEP_BUNDLES:-0}" == 1 ]]
}

# Boot CLONE with the export mounted read-only; wait until it answers.
boot_guest() {
  BOOTS=$(( BOOTS + 1 ))
  log "Booting $CLONE (boot $BOOTS; headless, silent, export mounted read-only)"
  tart run "$CLONE" --no-graphics --no-audio --dir=run:"$EXPORT":ro >"$EXPORT/tart-run-$BOOTS.log" 2>&1 &
  local boot_deadline=$(( SECONDS + BOOT_TIMEOUT_SECS ))
  until tart exec "$CLONE" true >/dev/null 2>&1; do
    (( SECONDS < boot_deadline )) || fail "guest not reachable within ${BOOT_TIMEOUT_SECS}s (see $EXPORT/tart-run-$BOOTS.log — kept until cleanup)"
    sleep 5
  done
}

# Lease ONE slot for the whole run, clone the golden once, boot it, copy the
# source in, generate every fixture and snapshot them. Sets CLONE and LEASE_ID.
start_guest() {
  # See Homelab protocols/tart-lease/PROTOCOL.md. One lease, released in
  # cleanup; the status first so a waiting project is visible in the log.
  if command -v tart-lease >/dev/null; then
    log "tart-lease status (anyone queued here waits for this whole run):"
    tart-lease status 2>&1 | sed 's/^/    /' || true
    LEASE_ID=$(tart-lease acquire --label "switchyard-uitests-$RUN_ID" --pid $$)
  fi

  # Owner-stamped name, `switchyard-uitest-<YYYYMMDD>-<HHMMSS>-<pid>-<index>`:
  # the stale sweep reads <pid> back and deletes the clone only once this run
  # is dead (#0424), so a concurrent run never deletes it.
  local index=1
  CLONE="switchyard-uitest-$(date +%Y%m%d-%H%M%S)-$$-$index"
  log "Cloning $GOLDEN → $CLONE (the only clone this run makes)"
  tart clone "$GOLDEN" "$CLONE"
  if [[ -n "$DISPLAY_SIZE" ]]; then
    log "Setting $CLONE's display to $DISPLAY_SIZE (UITEST_DISPLAY)"
    tart set "$CLONE" --display "$DISPLAY_SIZE"
  fi
  boot_guest
  log "Guest reachable; copying source, generating the fixtures once"
  tart exec "$CLONE" /bin/zsh -lc "rm -rf ${GUEST_SRC:?} ${GUEST_RESULTS:?} ${GUEST_FIXTURE_PATHS[*]} && mkdir -p $GUEST_RESULTS"
  tart exec "$CLONE" /bin/zsh -lc "cp -R '/Volumes/My Shared Files/run/src' $GUEST_SRC"
  # #0668's lesson, for every generator: no automatic gc or maintenance while
  # the fixtures are written, so nothing detached is still writing into a
  # repository when the snapshot below copies it.
  local nogc="export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=gc.auto GIT_CONFIG_VALUE_0=0 GIT_CONFIG_KEY_1=maintenance.auto GIT_CONFIG_VALUE_1=false;"
# The fixture the spike re-derivations (#0395 round 2) drive:
#   - four commits with distinctive subjects (History rows to select;
#     the chain's third commit has a non-root parent, so both
#     Swap-with-Child and Swap-with-Parent are enabled for it), each
#     touching a DIFFERENT file so a reorder replays cleanly — #0383's
#     first run measured a swap that stopped on conflicts because every
#     commit appended to the same file;
#   - two extra local branches (the sidebar's Branches section and the
#     filter-narrowing assertions);
#   - a remote-tracking ref and a tag (the sidebar's Remotes and Tags
#     sections start collapsed and must expand to show them).
  tart exec "$CLONE" /bin/zsh -lc \
  "$nogc git init --initial-branch=$GUEST_FIXTURE_BRANCH $GUEST_FIXTURE && \
   git -C $GUEST_FIXTURE config user.email uitest@example.invalid && \
   git -C $GUEST_FIXTURE config user.name 'Switchyard UI Test' && \
   cd $GUEST_FIXTURE && \
   printf 'root\n' > a.txt && git add a.txt && git commit -m '0382 root commit' && \
   printf 'second\n' > b.txt && git add b.txt && git commit -m '0382 second commit' && \
   printf 'third\n' > c.txt && git add c.txt && git commit -m '0382 third commit' && \
   printf 'tip\n' > d.txt && git add d.txt && git commit -m '0382 tip commit' && \
   git branch spike-side && git branch alpha-fork && git branch beta-older HEAD~2 && \
   git update-ref refs/remotes/origin/uitest-side HEAD && \
   git tag v0.1"
  # #0410: the branch-map fixture, from its own script in the export.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-map-fixture.sh $GUEST_MAP_FIXTURE"
  # #0442: the Changes-view fixture — a dirty working tree.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-changes-fixture.sh $GUEST_CHANGES_FIXTURE"
  # #0455: the Fetch/Pull/Push fixture — a bare remote and four clones.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-remote-fixture.sh $GUEST_REMOTE_FIXTURE"
  # #0496: the stash fixture — two stashes and a clean tree.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-stash-fixture.sh $GUEST_STASH_FIXTURE"
  # #0512: the switch fixture — a dirty switch-main, three branches, a
  # remote branch and a tag.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-switch-fixture.sh $GUEST_SWITCH_FIXTURE"
  # #0520: the file history and blame fixture — a renamed file, edited in
  # the working tree.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-blame-fixture.sh $GUEST_BLAME_FIXTURE"
  # #0533: the remote-management fixture — a clone with a stale
  # remote-tracking branch, and a second bare repository to add.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-remotes-fixture.sh $GUEST_REMOTES_FIXTURE"
  # #0542: the diff options fixture — a re-indent, an edit and a
  # whitespace-only file in the working tree, and a whitespace-only commit.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-diffopts-fixture.sh $GUEST_DIFFOPTS_FIXTURE"
  # #0555: the large-history fixture — 6,002 commits and 1,000 tags.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-large-history-fixture.sh $GUEST_LARGE_FIXTURE"
  # #0568: the commit composer fixture — three authors, a commit.template
  # and a staged file.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-composer-fixture.sh $GUEST_COMPOSER_FIXTURE"
  # #0582: the Fixup with Parent fixture — four commits on fixup-main and a
  # staged file.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-fixup-fixture.sh $GUEST_FIXUP_FIXTURE"
  # #0578: the merge fixture — docs2 adds a file; ff/ and diverged/ shapes.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-merge-fixture.sh $GUEST_MERGE_FIXTURE"
  # #0591: the history-operation fixture — main plus seven branches, one
  # repository copy per history spike class.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-history-ops-fixture.sh $GUEST_HISTORY_FIXTURE"
  # #0731: the external-changes fixture -- two commits and a clean tree;
  # the spike commits into it with the embedded CLI and plain git.
  tart exec "$CLONE" /bin/zsh -lc \
  "$nogc git init --initial-branch=external-main $GUEST_EXTERNAL_FIXTURE && \
   git -C $GUEST_EXTERNAL_FIXTURE config user.email uitest@example.invalid && \
   git -C $GUEST_EXTERNAL_FIXTURE config user.name 'Switchyard UI Test' && \
   git -C $GUEST_EXTERNAL_FIXTURE config commit.gpgsign false && \
   cd $GUEST_EXTERNAL_FIXTURE && \
   printf 'one\\n' > one.txt && git add one.txt && git commit -m '0731 first commit' && \
   printf 'two\\n' > two.txt && git add two.txt && git commit -m '0731 second commit'"
  # #0730: four repositories, three of which no window shows.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-unseen-fixture.sh $GUEST_UNSEEN_FIXTURE"
  # #0738: the website hero repository -- small, so always generated.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-hero-fixture.sh $GUEST_HERO_FIXTURE"
  # #0788: a PNG, an SVG and a PDF, committed, modified, and modified again
  # in the working tree.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-images-fixture.sh $GUEST_IMAGES_FIXTURE"
  # #0789: a commit whose file list and diff both scroll.
  tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-scroll-fixture.sh $GUEST_SCROLL_FIXTURE"
  # #0638: the tour repository, when this run exported one.
  if [[ -n "$TOUR_REPO" ]]; then
    tart exec "$CLONE" /bin/zsh -lc "$nogc zsh $GUEST_SRC/scripts/uitest-fixtures/make-tour-fixture.sh '/Volumes/My Shared Files/run/tour/${TOUR_REPO:t}' $GUEST_TOUR_DIR/${TOUR_REPO:t}"
  fi
  local actual_branch
  actual_branch="$(tart exec "$CLONE" /bin/zsh -lc "git -C $GUEST_FIXTURE symbolic-ref --short HEAD" | tr -d '[:space:]')"
  [[ "$actual_branch" == "$GUEST_FIXTURE_BRANCH" ]] \
    || fail "guest fixture branch is '$actual_branch', expected '$GUEST_FIXTURE_BRANCH'"
  log "Snapshotting the fixtures (APFS clones; restored before every class)"
  tart exec "$CLONE" /bin/zsh -lc "zsh $GUEST_HELPER snapshot ${GUEST_FIXTURE_PATHS[*]}"
}

# Build the Debug app and the UI-test bundle once. 0 on success; on failure
# the log is pulled and its tail printed.
build_for_testing() {
  log "Building the app and UI tests once (build-for-testing)"
  set +e
  tart exec "$CLONE" /bin/zsh -lc \
    "cd $GUEST_SRC && xcodebuild build-for-testing -project Switchyard.xcodeproj -scheme 'Switchyard UITests' \
       -destination 'platform=macOS' -derivedDataPath $GUEST_DD \
       CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO ENABLE_APP_SANDBOX=NO \
       > $GUEST_RESULTS/xcodebuild-build-for-testing.log 2>&1"
  local rc=$?
  set -e
  (( rc == 0 )) && return 0
  local out="$RESULTS_DIR/build-for-testing"
  mkdir -p "$out"
  tart exec "$CLONE" /bin/zsh -lc "cat $GUEST_RESULTS/xcodebuild-build-for-testing.log" > "$out/xcodebuild-build-for-testing.log" || true
  log "BUILD FAILED (exit $rc) — no class can run; tail of $out/xcodebuild-build-for-testing.log:"
  tail -40 "$out/xcodebuild-build-for-testing.log" || true
  (( rc > TEST_RC )) && TEST_RC=$rc
  return "$rc"
}

# Per-class guest state: the GitUp tour's app and the system appearance
# (#0649, #0661, #0670). Switchyard's Dark classes use `-uiTestDarkAppearance`
# (#0606), so only the GitUp tour changes the system appearance, and the
# class after it gets Light back.
prepare_class() {
  local label="$1" want=light
  # #0649/#0661: GitUp, installed where Launch Services finds it by bundle id
  # (co.gitup.mac), with no quarantine flag to raise a first-open dialog --
  # once, before the first GitUp class, so a GitUp failure cannot take the
  # Switchyard tours (which run first and are already pulled) with it.
  if [[ -n "$GITUP_APP" && "$label" == spike-0649-* ]] && (( ! GITUP_INSTALLED )); then
    tart exec "$CLONE" /bin/zsh -lc "rm -rf /Applications/GitUp.app && ditto -x -k '/Volumes/My Shared Files/run/apps/GitUp.app.zip' /Applications && xattr -dr com.apple.quarantine /Applications/GitUp.app && /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/GitUp.app"
    GITUP_INSTALLED=1
  fi
  [[ "$label" == spike-0649-*-(light|dark) ]] && want="${label##*-}"
  if [[ "$want" != "$GUEST_APPEARANCE" ]]; then
    # #0670: GitUp follows the system; `defaults write -g` left the guest
    # Light. A failure is logged, not fatal: the spike's luminance check is
    # what fails the run.
    if tart exec "$CLONE" /bin/zsh -lc "mkdir -p $GUEST_SRC/build && { [[ -x $GUEST_SRC/build/set-appearance ]] || xcrun clang -o $GUEST_SRC/build/set-appearance $GUEST_SRC/scripts/uitest-fixtures/set-appearance.c; } && $GUEST_SRC/build/set-appearance $want"; then
      GUEST_APPEARANCE="$want"
    else
      log "[$label] WARNING: could not switch the guest to $want — the spike's luminance check will fail"
    fi
  fi
}

# run_class <label> <class>: one `test-without-building` invocation for one
# class (SmokeUITests as launch #1), after a fixture and app-state reset, in
# its own guest directory $GUEST_RESULTS/<label> (each label runs once per
# run; guest-uitest.sh refuses a directory that exists). Prints the class's
# Test Case lines (what ui-test.sh counts), then pulls its log and its
# leftovers report -- and its .xcresult only when uitest_keep_bundle says so.
run_class() {
  local label="$1" class="$2" rc output
  prepare_class "$label"
  # disarm: a per-class run resets between invocations, as before #0681.
  tart exec "$CLONE" /bin/zsh -lc "zsh $GUEST_HELPER disarm && zsh $GUEST_HELPER reset ${GUEST_FIXTURE_PATHS[*]}"
  log "[$label] $class"
  set +e
  output="$(tart exec "$CLONE" /bin/zsh -lc "zsh $GUEST_HELPER run-class $GUEST_SRC $GUEST_DD $GUEST_RESULTS/$label $label $class")"
  rc=$?
  set -e
  print -r -- "$output"
  (( rc > TEST_RC )) && TEST_RC=$rc

  local out="$RESULTS_DIR/$label" exclude="--exclude UITests-$label.xcresult"
  mkdir -p "$out"
  uitest_keep_bundle "$label" "$rc" && exclude=""
  tart exec "$CLONE" /bin/zsh -lc "tar -C $GUEST_RESULTS/$label $exclude -cf - . && zsh $GUEST_HELPER discard $GUEST_RESULTS/$label" | tar -x -C "$out"
}

# run_batch <label> <entry-label> <class> [<entry-label> <class>]...: #0681 --
# the classes in ONE `test-without-building` invocation with no SmokeUITests
# launch, in guest directory $GUEST_RESULTS/<label>. The runner's BatchReset
# restores the fixtures and the app's state before each class (armed here);
# the reset in front kills any runner a previous invocation left. Prints every
# class's Test Case lines plus a failed one for any class that reported
# nothing, then pulls the batch's log -- its .xcresult only on failure.
run_batch() {
  local label="$1" classes=() rc output missing; shift
  prepare_class "$1"
  while (( $# >= 2 )); do classes+=( "$2" ); shift 2; done
  tart exec "$CLONE" /bin/zsh -lc "zsh $GUEST_HELPER reset ${GUEST_FIXTURE_PATHS[*]} && zsh $GUEST_HELPER arm ${GUEST_FIXTURE_PATHS[*]}"
  log "[$label] ${#classes} class(es) in one invocation: ${classes[*]}"
  set +e
  output="$(tart exec "$CLONE" /bin/zsh -lc "zsh $GUEST_HELPER run-batch $GUEST_SRC $GUEST_DD $GUEST_RESULTS/$label $label ${classes[*]}")"
  rc=$?
  set -e
  print -r -- "$output"
  missing="$(uitest_unreported "$output" "${classes[@]}")"
  if [[ -n "$missing" ]]; then
    print -r -- "$missing"
    (( rc == 0 )) && rc=1
  fi
  (( rc > TEST_RC )) && TEST_RC=$rc

  local out="$RESULTS_DIR/$label" exclude="--exclude UITests-$label.xcresult"
  mkdir -p "$out"
  uitest_keep_bundle "$label" "$rc" && exclude=""
  tart exec "$CLONE" /bin/zsh -lc "tar -C $GUEST_RESULTS/$label $exclude -cf - . && zsh $GUEST_HELPER discard $GUEST_RESULTS/$label" | tar -x -C "$out"
}

# #0434: the launch smoke. XCUITest is not how a person starts the app, and
# it tolerated a Debug build that dies in dyld on an ordinary launch (see
# issues/0434.md for why). So: build the `Switchyard` scheme Debug and
# unsigned exactly as a person does (its own derived data, without the UI
# tests' ENABLE_APP_SANDBOX=NO), `open` it on the fixture, and require the
# process alive 10 s later with no new crash report in the guest's
# ~/Library/Logs/DiagnosticReports. It runs LAST, after every XCUITest class,
# so a direct launch can never count against the XCUITest launch quirk.
run_launch_smoke() {
  local label="launch-smoke"
  tart exec "$CLONE" /bin/zsh -lc "zsh $GUEST_HELPER reset ${GUEST_FIXTURE_PATHS[*]} && mkdir -p $GUEST_RESULTS/$label"
  log "[$label] Building the Debug Switchyard scheme unsigned and opening it"
  set +e
  local rc
  tart exec "$CLONE" /bin/zsh -lc "
    cd $GUEST_SRC
    xcodebuild build -project Switchyard.xcodeproj -scheme Switchyard -destination 'platform=macOS' \
      -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
      > $GUEST_RESULTS/$label/xcodebuild-$label.log 2>&1 \
      || { echo 'LAUNCH SMOKE FAILED: xcodebuild build failed'; exit 1; }
    app=$GUEST_SRC/build/dd/Build/Products/Debug/Switchyard.app
    # The golden image runs with SIP disabled, and a SIP-disabled Mac waives the
    # library validation the hardened runtime implies: the #0434 build that died
    # on the host launched fine here. An EXPLICIT library-validation flag is
    # still enforced with SIP off (both measured 2026-09-27, issues/0434.md), so
    # a hardened main executable is re-signed ad-hoc with it and the guest then
    # refuses what a stock Mac refuses. Ad-hoc only: no identity, no keychain.
    if codesign -dv \$app 2>&1 | grep -q '^CodeDirectory.*flags=.*runtime'; then
      codesign --force --sign - --options library,runtime \$app \
        || { echo 'LAUNCH SMOKE FAILED: could not add library-validation'; exit 1; }
      echo 'hardened runtime present: library validation made explicit (SIP is off in the guest)'
    fi
    reports=\$HOME/Library/Logs/DiagnosticReports
    mkdir -p \$reports
    before=\$(ls \$reports | grep -c '^Switchyard')
    open -n \$app --args -uiTestRealSurfaces -uiTestRepository $GUEST_FIXTURE
    sleep 10
    alive=\$(pgrep -x Switchyard)
    after=\$(ls \$reports | grep -c '^Switchyard')
    cp \$reports/Switchyard*(N) $GUEST_RESULTS/$label/
    pkill -x Switchyard
    echo \"pid=\${alive:-none} crash-reports-before=\$before after=\$after\"
    if [[ -n \$alive ]] && (( after == before )); then
      echo 'LAUNCH SMOKE PASSED'
    else
      echo 'LAUNCH SMOKE FAILED: the app died or left a crash report'
      exit 1
    fi
  " 2>&1 | tee "$EXPORT/launch-smoke.out"
  rc=${pipestatus[1]}
  set -e
  (( rc > TEST_RC )) && TEST_RC=$rc

  local out="$RESULTS_DIR/$label"
  mkdir -p "$out"
  cp "$EXPORT/launch-smoke.out" "$out/launch-smoke.out"
  tart exec "$CLONE" /bin/zsh -lc "tar -C $GUEST_RESULTS/$label -cf - ." | tar -x -C "$out"
}

# --- What to run ------------------------------------------------------------
#
# Selectors (any number; the union runs, each class once): an issue number
# (`0383`), a group (`history`, `map`, `changes`), a class name (what
# ui-test.sh lists as failed), a label (`spike-0606-dark`), `launch` (the
# launch smoke), `tour`/`tour-gitup`/`tour-both` (scripts/screenshot-tour-vm.sh),
# or `hero` (scripts/website-hero-vm.sh, #0738).
# No selector runs every spike plus the launch smoke, never the tours or hero.

if (( ${SELECTORS[(Ie)tour]} || ${SELECTORS[(Ie)tour-gitup]} || ${SELECTORS[(Ie)tour-both]} )); then
  [[ -n "$TOUR_REPO" ]] || fail "the tour needs UITEST_TOUR_REPO — run scripts/screenshot-tour-vm.sh"
fi
if (( ${SELECTORS[(Ie)tour-gitup]} || ${SELECTORS[(Ie)tour-both]} )); then
  [[ -n "$GITUP_APP" ]] || fail "the GitUp tour needs UITEST_GITUP_APP — run scripts/screenshot-tour-vm.sh --app gitup"
fi

selected=( ${(f)"$(uitest_select "${SELECTORS[@]}")"} )
want_launch=0
uitest_wants_launch "${SELECTORS[@]}" && want_launch=1
log "Selected ${#selected} class(es)$( (( want_launch )) && print -n ' plus the launch smoke') for '${SELECTORS[*]:-all}'"

if (( ${#selected} > 0 || want_launch )); then
  start_guest
  if (( ${#selected} > 0 )) && build_for_testing; then
    # #0678: UITEST_GIT_PROFILE=1 -- per-invocation git cost in this guest,
    # then a trace2 perf record of every git the run starts, pulled back to
    # $RESULTS_DIR/git-profile/. Diagnostics only; off by default.
    if [[ "${UITEST_GIT_PROFILE:-0}" == 1 ]]; then
      log "Git profile (UITEST_GIT_PROFILE=1): per-call cost, then trace2 for the run"
      tart exec "$CLONE" /bin/zsh -lc "zsh $GUEST_HELPER git-profile $GUEST_FIXTURE $GUEST_RESULTS/git-profile"
    fi
    batch_index=0
    for step in ${(f)"$(uitest_plan "${UITEST_BATCH_SIZE:-20}" "${selected[@]}")"}; do
      if [[ "$step" == per-class\ * ]]; then
        run_class ${=step#per-class }
      else
        batch_index=$(( batch_index + 1 ))
        run_batch "batch-$(printf %02d $batch_index)" ${=step#batch }
      fi
    done
  fi
  if [[ "${UITEST_GIT_PROFILE:-0}" == 1 ]] && (( ${#selected} > 0 )); then
    mkdir -p "$RESULTS_DIR/git-profile"
    tart exec "$CLONE" /bin/zsh -lc "git config --global --unset trace2.perfTarget; tar -C $GUEST_RESULTS/git-profile -cf - ." | tar -x -C "$RESULTS_DIR/git-profile" || true
    log "Git profile: $(ls "$RESULTS_DIR/git-profile" | wc -l | tr -d ' ') trace file(s) in $RESULTS_DIR/git-profile/"
  fi
  (( want_launch )) && run_launch_smoke
  log "Boots: $BOOTS, all of one clone ($CLONE)"
fi

print ""
if (( TEST_RC == 0 )); then
  log "RESULT: TEST SUCCEEDED (exit 0)"
else
  log "RESULT: TEST FAILED (exit $TEST_RC)"
fi
if [[ -f "$RESULTS_DIR/launch-smoke/launch-smoke.out" ]]; then
  print -r -- "--- launch-smoke"
  grep -E '^pid=|LAUNCH SMOKE|library validation' "$RESULTS_DIR/launch-smoke/launch-smoke.out" || true
fi
for log_file in "$RESULTS_DIR"/spike-*/xcodebuild-*.log(N); do
  [[ -f "$log_file" ]] || continue
  print -r -- "--- $(basename "$log_file")"
  grep -E 'Test Case .* (passed|failed)|TEST (SUCCEEDED|FAILED)' "$log_file" | tail -8 || true
done
# #0681: a batch's log holds many classes -- its failures and verdict only.
for log_file in "$RESULTS_DIR"/batch-*/xcodebuild-*.log(N); do
  [[ -f "$log_file" ]] || continue
  print -r -- "--- $(basename "$log_file") ($(grep -cE "^Test Case '.*' passed" "$log_file" || true) passed)"
  grep -E "^Test Case '.*' failed|TEST (SUCCEEDED|FAILED|EXECUTE FAILED)" "$log_file" || true
done
print ""
log "Results: $RESULTS_DIR/ (an .xcresult is kept only for a failed batch or class, or a tour)"

exit "$TEST_RC"
