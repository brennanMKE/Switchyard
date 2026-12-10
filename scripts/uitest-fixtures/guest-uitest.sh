#!/bin/zsh
# guest-uitest.sh — #0677: the guest half of scripts/run-ui-tests-vm.sh.
#
# Runs INSIDE the Tart guest, never on the host: run-ui-tests-vm.sh calls it
# through `tart exec` from the source copy in the guest. One clone serves a
# whole run, so the state a fresh clone used to give every class is restored
# here instead.
#
#   snapshot <path>...   APFS-clone each fixture path into $PRISTINE (once,
#                        right after the fixtures are generated).
#   reset <path>...      Quit the app, the UI-test runner and System
#                        Settings (a banner click opens it, #0677 round 2),
#                        clear what the app persists (defaults, saved window
#                        state, recent documents, its state directory,
#                        pasteboard), and restore each path from $PRISTINE.
#                        A path with no snapshot is just removed.
#   reset-between <path>...
#                        #0681: `reset` minus the UI-test runner, which is
#                        the caller -- SwitchyardUITests/BatchReset.swift
#                        runs this before every class of a batch.
#   arm <path>...        #0681: write $ARMED, the script BatchReset runs
#                        (`reset-between` for these paths). `disarm`
#                        removes it.
#   run-class <src> <derived-data> <out> <label> <class>
#                        `xcodebuild test-without-building` for SmokeUITests
#                        (launch #1, the launch-count quirk) plus <class>;
#                        full log and .xcresult in <out>, plus what the class
#                        left behind (home-changes-<label>.txt: files under
#                        $HOME and the per-user temp dir written during the
#                        class; processes-<label>.txt: what is still running);
#                        prints only the lines run-ui-tests-vm.sh and
#                        ui-test.sh read; exits with xcodebuild's status.
#                        <out> must not exist yet: every invocation gets its
#                        own directory (#0677 round 2).
#   run-batch <src> <derived-data> <out> <label> <class>...
#                        #0681: the classes in ONE `test-without-building`,
#                        no SmokeUITests; otherwise as run-class. Needs
#                        `arm` first, or nothing resets between classes.
#   discard <path>...    Remove result directories under $RESULTS_ROOT.
#   git-profile <fixture> <dir>
#                        #0678 (UITEST_GIT_PROFILE=1): per-call git cost here,
#                        then trace2 perf records of every git under <dir>.
#
# Fixtures are restored to the paths they were generated at, so absolute
# paths inside them (a clone's `origin` URL, commit.template) stay valid.
set -uo pipefail

PRISTINE="/Users/admin/uitest-pristine"
RESULTS_ROOT="/Users/admin/results"
APP_ID="co.sstools.Switchyard"
# #0681: must match BatchReset.armedScript in SwitchyardUITests/BatchReset.swift.
ARMED="/Users/admin/uitest-batch-reset.zsh"

# reset_state <kill-runner 0|1> <path>...: the body of `reset`.
reset_state() {
  local runner="$1" p; shift
  pkill -x Switchyard
  pkill -x 'System Settings'
  (( runner )) && pkill -f 'SwitchyardUITests-Runner'
  for i in {1..50}; do
    pgrep -x Switchyard >/dev/null || pgrep -x 'System Settings' >/dev/null \
      || { (( runner )) && pgrep -f 'SwitchyardUITests-Runner' >/dev/null; } || break
    sleep 0.2
  done
  pkill -9 -x Switchyard
  pkill -9 -x 'System Settings'
  (( runner )) && pkill -9 -f 'SwitchyardUITests-Runner'
  defaults delete "$APP_ID" >/dev/null 2>&1
  # #0677 round 2, the launch-count quirk's cause (measured 2026-12-04):
  # XCUITest kills the app, AppKit keeps restorable "crash" state through
  # talagentd (it survived this reset's delete of ~/Library/Saved
  # Application State), and the next launch logs hasPersistentStateToRestore=1, restores
  # nothing (the WindowGroup has .restorationBehavior(.disabled)) and so
  # opens no window. Ignoring persisted state makes every launch a fresh one.
  defaults write "$APP_ID" ApplePersistenceIgnoreState -bool YES
  rm -rf "$HOME/Library/Saved Application State/$APP_ID.savedState"
  rm -rf "$HOME/Library/Saved Application State/com.apple.systempreferences.savedState"
  rm -rf "$HOME/.local/state/switchyard"
  rm -f "$HOME/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/$APP_ID".sfl*(N)
  pbcopy < /dev/null
  for p in "$@"; do
    [[ "$p" == /Users/admin/?* ]] || { print -r -- "reset: refusing $p" >&2; return 1; }
    rm -rf "$p"
    if [[ -e "$PRISTINE/${p:t}" ]]; then
      cp -Rpc "$PRISTINE/${p:t}" "$p" || { print -r -- "reset: could not restore $p" >&2; return 1; }
    fi
  done
  return 0
}

# leftovers <out> <label>: what the class(es) left behind -- the state a
# fresh clone never had. Diagnostics only: never fails anything.
leftovers() {
  local out="$1" label="$2" root
  {
    for root in "$HOME" "$(getconf DARWIN_USER_DIR)"; do
      find "$root" -xdev \
        \( -path "$HOME/src" -o -path "$RESULTS_ROOT" -o -path "$PRISTINE" -o -path "$HOME/uitest-*" \
           -o -path "$HOME/Library/Developer" \) -prune -o -newer "$out/.started" -print 2>/dev/null | head -400
    done
  } > "$out/home-changes-$label.txt"
  ps -axo pid,etime,comm | grep -iE 'switchyard|system settings|xctest|testmanagerd|notificationcenter' \
    | grep -v grep > "$out/processes-$label.txt"
  ls -la "$HOME/Library/Saved Application State" >> "$out/processes-$label.txt" 2>&1
}

cmd="${1:-}"
(( $# > 0 )) && shift

case "$cmd" in
  snapshot)
    rm -rf "${PRISTINE:?}"
    mkdir -p "$PRISTINE"
    for p in "$@"; do
      [[ -e "$p" ]] || continue
      cp -Rpc "$p" "$PRISTINE/${p:t}" || { print -r -- "snapshot: could not copy $p" >&2; exit 1; }
    done
    ;;
  reset)
    reset_state 1 "$@"
    exit $?
    ;;
  reset-between)
    reset_state 0 "$@"
    exit $?
    ;;
  arm)
    (( $# > 0 )) || { print -r -- "usage: arm <path>..." >&2; exit 2; }
    print -r -- "exec /bin/zsh ${0:A} reset-between ${(q)@}" > "$ARMED"
    ;;
  disarm)
    rm -f "$ARMED"
    ;;
  run-class)
    (( $# == 5 )) || { print -r -- "usage: run-class <src> <derived-data> <out> <label> <class>" >&2; exit 2; }
    src="$1" dd="$2" out="$3" label="$4" class="$5"
    [[ -e "$out" ]] && { print -r -- "run-class: $out already exists -- every invocation needs its own directory" >&2; exit 2; }
    mkdir -p "$out"
    touch "$out/.started"
    cd "$src" || exit 2
    xcodebuild test-without-building -project Switchyard.xcodeproj -scheme 'Switchyard UITests' \
      -destination 'platform=macOS' -derivedDataPath "$dd" \
      CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO ENABLE_APP_SANDBOX=NO \
      -resultBundlePath "$out/UITests-$label.xcresult" \
      -only-testing:SwitchyardUITests/SmokeUITests \
      -only-testing:"SwitchyardUITests/$class" \
      > "$out/xcodebuild-$label.log" 2>&1
    rc=$?
    grep -E "^Test Case '.*' (passed|failed)|error: -\[|opened no window within|\*\* TEST (SUCCEEDED|FAILED|EXECUTE FAILED)" \
      "$out/xcodebuild-$label.log"
    leftovers "$out" "$label"
    exit $rc
    ;;
  run-batch)
    # #0681 (umbrella #0678): several classes in ONE `xcodebuild
    # test-without-building`, no SmokeUITests launch first (#0677 round 2's
    # ApplePersistenceIgnoreState ended the launch-count quirk; measured
    # 2026-12-04, 10 classes, 10 windows). BatchReset.swift resets the
    # fixtures and the app's state before each class through `arm`'s script.
    (( $# >= 5 )) || { print -r -- "usage: run-batch <src> <derived-data> <out> <label> <class>..." >&2; exit 2; }
    src="$1" dd="$2" out="$3" label="$4"; shift 4
    [[ -e "$out" ]] && { print -r -- "run-batch: $out already exists -- every invocation needs its own directory" >&2; exit 2; }
    [[ -f "$ARMED" ]] || { print -r -- "run-batch: not armed ($ARMED missing) -- nothing would reset between classes" >&2; exit 2; }
    mkdir -p "$out"
    touch "$out/.started"
    cd "$src" || exit 2
    only=()
    for c in "$@"; do only+=( -only-testing:"SwitchyardUITests/$c" ); done
    xcodebuild test-without-building -project Switchyard.xcodeproj -scheme 'Switchyard UITests' \
      -destination 'platform=macOS' -derivedDataPath "$dd" \
      CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO ENABLE_APP_SANDBOX=NO \
      -resultBundlePath "$out/UITests-$label.xcresult" \
      "${only[@]}" \
      > "$out/xcodebuild-$label.log" 2>&1
    rc=$?
    grep -E "^Test Case '.*' (passed|failed)|error: -\[|opened no window within|BATCH RESET|\*\* TEST (SUCCEEDED|FAILED|EXECUTE FAILED)" \
      "$out/xcodebuild-$label.log"
    # #0678: a crash report carries no exception reason; the app's own log does.
    (( rc != 0 )) && /usr/bin/log show --last 30m --style compact \
      --predicate 'process == "Switchyard" AND (messageType == error OR messageType == fault OR eventMessage CONTAINS[c] "exception")' \
      > "$out/app-log-$label.txt" 2>&1
    leftovers "$out" "$label"
    exit $rc
    ;;
  git-profile)
    # #0678: UITEST_GIT_PROFILE=1 -- what one git invocation costs in this
    # guest, then trace2 perf records for every git the run starts (the
    # app's, the runner's GitAssertions) under <dir>. Diagnostics only.
    (( $# == 2 )) || { print -r -- "usage: git-profile <fixture> <trace-dir>" >&2; exit 2; }
    fixture="$1" dir="$2"
    zmodload zsh/datetime
    bench() {  # bench <label> <n> <command>...
      local label="$1" n="$2" t0 i; shift 2
      t0=$EPOCHREALTIME
      for i in {1..$n}; do "$@" >/dev/null 2>&1; done
      printf 'GIT PROFILE %-38s %7.1f ms/call (n=%d)\n' "$label" $(( (EPOCHREALTIME - t0) * 1000.0 / n )) $n
    }
    direct="$(xcrun -f git)"
    print -r -- "GIT PROFILE /usr/bin/git -> $direct; $(git --version)"
    bench '/usr/bin/git --version (xcrun shim)' 20 /usr/bin/git --version
    bench 'direct git --version' 20 "$direct" --version
    bench '/bin/echo (process spawn floor)' 20 /bin/echo
    bench 'git status (shim)' 10 /usr/bin/git -C "$fixture" status --porcelain=v2
    bench 'git status (direct)' 10 "$direct" -C "$fixture" status --porcelain=v2
    bench 'git rev-parse HEAD (shim)' 20 /usr/bin/git -C "$fixture" rev-parse HEAD
    print -r -- "GIT PROFILE config:"; git -C "$fixture" config --show-origin --list | sed 's/^/    /'
    print -r -- "GIT PROFILE spotlight: $(mdutil -s / 2>&1 | tr '\n' ' ')"
    rm -rf "$dir" && mkdir -p "$dir"
    git config --global trace2.perfTarget "$dir"
    git config --global trace2.perfBrief false
    git config --global trace2.envVars 'DYLD_INSERT_LIBRARIES,DYLD_LIBRARY_PATH,DYLD_FRAMEWORK_PATH,MallocStackLogging,GIT_DIR'
    ;;
  discard)
    for p in "$@"; do
      [[ "$p" == "$RESULTS_ROOT"/?* ]] || { print -r -- "discard: refusing $p" >&2; exit 1; }
      rm -rf "$p"
    done
    ;;
  *)
    print -r -- "usage: guest-uitest.sh snapshot|reset|reset-between|arm|disarm|run-class|run-batch|discard …" >&2
    exit 2
    ;;
esac
