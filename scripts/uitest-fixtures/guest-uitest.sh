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
#   discard <path>...    Remove result directories under $RESULTS_ROOT.
#
# Fixtures are restored to the paths they were generated at, so absolute
# paths inside them (a clone's `origin` URL, commit.template) stay valid.
set -uo pipefail

PRISTINE="/Users/admin/uitest-pristine"
RESULTS_ROOT="/Users/admin/results"
APP_ID="co.sstools.Switchyard"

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
    pkill -x Switchyard
    pkill -x 'System Settings'
    pkill -f 'SwitchyardUITests-Runner'
    for i in {1..50}; do
      pgrep -x Switchyard >/dev/null || pgrep -x 'System Settings' >/dev/null \
        || pgrep -f 'SwitchyardUITests-Runner' >/dev/null || break
      sleep 0.2
    done
    pkill -9 -x Switchyard
    pkill -9 -x 'System Settings'
    pkill -9 -f 'SwitchyardUITests-Runner'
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
      [[ "$p" == /Users/admin/?* ]] || { print -r -- "reset: refusing $p" >&2; exit 1; }
      rm -rf "$p"
      if [[ -e "$PRISTINE/${p:t}" ]]; then
        cp -Rpc "$PRISTINE/${p:t}" "$p" || { print -r -- "reset: could not restore $p" >&2; exit 1; }
      fi
    done
    exit 0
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
    # What the class left behind -- the state a fresh clone never had.
    # Diagnostics only: never fails the class.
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
    exit $rc
    ;;
  run-batch)
    # #0681 (umbrella #0678): several classes in ONE `xcodebuild
    # test-without-building`, no SmokeUITests launch first. Only safe for
    # classes that leave the fixtures and the app's defaults as they found
    # them (or reset them themselves): nothing restores state between classes.
    (( $# >= 5 )) || { print -r -- "usage: run-batch <src> <derived-data> <out> <label> <class>..." >&2; exit 2; }
    src="$1" dd="$2" out="$3" label="$4"; shift 4
    [[ -e "$out" ]] && { print -r -- "run-batch: $out already exists -- every invocation needs its own directory" >&2; exit 2; }
    mkdir -p "$out"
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
    grep -E "^Test Case '.*' (passed|failed)|error: -\[|opened no window within|\*\* TEST (SUCCEEDED|FAILED|EXECUTE FAILED)" \
      "$out/xcodebuild-$label.log"
    exit $rc
    ;;
  discard)
    for p in "$@"; do
      [[ "$p" == "$RESULTS_ROOT"/?* ]] || { print -r -- "discard: refusing $p" >&2; exit 1; }
      rm -rf "$p"
    done
    ;;
  *)
    print -r -- "usage: guest-uitest.sh snapshot|reset|run-class|discard …" >&2
    exit 2
    ;;
esac
