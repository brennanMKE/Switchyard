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
#   reset <path>...      Quit the app, clear what it persists (defaults,
#                        saved window state, recent documents, pasteboard),
#                        and restore each path from $PRISTINE. A path with no
#                        snapshot is just removed.
#   run-class <src> <derived-data> <out> <label> <class>
#                        `xcodebuild test-without-building` for SmokeUITests
#                        (launch #1, the launch-count quirk) plus <class>;
#                        full log and .xcresult in <out>; prints only the
#                        lines run-ui-tests-vm.sh and ui-test.sh read; exits
#                        with xcodebuild's status.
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
    for i in {1..50}; do pgrep -x Switchyard >/dev/null || break; sleep 0.2; done
    pkill -9 -x Switchyard
    defaults delete "$APP_ID" >/dev/null 2>&1
    rm -rf "$HOME/Library/Saved Application State/$APP_ID.savedState"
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
    mkdir -p "$out"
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
