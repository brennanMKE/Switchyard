#!/usr/bin/env zsh
# Verify a Switchyard .dmg is ready for distribution (#0737, adapted from
# Batty's scripts/verify-dmg.sh): signed, notarized, stapled, and accepted by
# Gatekeeper — including a simulation of the "downloaded from Safari"
# quarantine scenario the recipient will actually hit.
#
# Usage: scripts/verify-dmg.sh <path/to/file.dmg>
#
# Exit code is 0 only if every check passes. A DMG from
# `scripts/release.sh --no-notarize` is expected to fail the stapler and
# Gatekeeper checks (reported as "signed but NOT notarized") and pass the rest.
#
# Switchyard has no entitlements and no provisioning profile, so Batty's
# profile / iCloud checks are not here (docs/code-signing.md).
#
#   SWITCHYARD_NOTARY_PROFILE=<name>  notarytool keychain profile for the
#                                     informational history (default sstools-notary)

set -uo pipefail

if [[ $# -ne 1 ]]; then
    print -u2 "usage: $0 <path/to/file.dmg>"
    exit 2
fi

DMG="$1"
if [[ ! -f "$DMG" ]]; then
    print -u2 "error: not a file: $DMG"
    exit 2
fi

# Track failures so we can run every check before exiting.
FAILS=0
NOT_NOTARIZED=0
MOUNT_POINT=""
TEST_DIR=""

cleanup() {
    if [[ -n "$MOUNT_POINT" && -d "$MOUNT_POINT" ]]; then
        hdiutil detach "$MOUNT_POINT" -quiet 2>/dev/null || true
    fi
    if [[ -n "$TEST_DIR" && -d "$TEST_DIR" ]]; then
        rm -rf "$TEST_DIR"
    fi
}
trap cleanup EXIT INT TERM

step() { print "\n==> $*"; }
pass() { print "    PASS: $*"; }
fail() { print "    FAIL: $*"; FAILS=$((FAILS + 1)); }

# Classify spctl output: notarized / unnotarized (signed, Developer ID) / rejected.
gatekeeper_verdict() {
    if print -r -- "$1" | grep -q "source=Notarized Developer ID"; then
        print notarized
    elif print -r -- "$1" | grep -qE "source=(Unnotarized )?Developer ID"; then
        print unnotarized
    else
        print rejected
    fi
}

# 1. Stapler ticket --------------------------------------------------------
step "Stapler ticket attached"
if xcrun stapler validate "$DMG" >/dev/null 2>&1; then
    pass "ticket present and valid"
else
    fail "no stapled ticket — recipients without internet will see Gatekeeper warnings"
fi

# 2. Gatekeeper assessment of the DMG --------------------------------------
step "Gatekeeper assessment (DMG)"
SPCTL_OUT=$(spctl --assess --type open --context context:primary-signature -vv "$DMG" 2>&1 || true)
print -r -- "$SPCTL_OUT" | sed 's/^/    /'
case "$(gatekeeper_verdict "$SPCTL_OUT")" in
    notarized)   pass "notarized + signed" ;;
    unnotarized) fail "signed but NOT notarized — Gatekeeper will warn recipients"; NOT_NOTARIZED=1 ;;
    *)           fail "not accepted by Gatekeeper" ;;
esac

# 3. Codesign verification of the DMG --------------------------------------
step "Codesign verification (DMG)"
if codesign --verify --verbose=2 "$DMG" >/dev/null 2>&1; then
    pass "DMG signature valid"
else
    fail "DMG signature invalid or missing"
fi

# 4. Quarantine simulation -------------------------------------------------
step "Quarantine simulation (recipient downloads from Safari)"
TEST_DIR="$(mktemp -d)"
TEST_COPY="$TEST_DIR/${DMG:t}"
cp "$DMG" "$TEST_COPY"
xattr -w com.apple.quarantine \
    "0083;$(printf '%x' "$(date +%s)");Safari;|com.apple.Safari" \
    "$TEST_COPY"
QSPCTL_OUT=$(spctl --assess --type open --context context:primary-signature -vv "$TEST_COPY" 2>&1 || true)
if [[ "$(gatekeeper_verdict "$QSPCTL_OUT")" == notarized ]]; then
    pass "quarantined copy still accepted (recipient will see no warning)"
else
    print -r -- "$QSPCTL_OUT" | sed 's/^/    /'
    fail "quarantined copy rejected — recipients WILL see Gatekeeper warnings"
fi

# 5-8. Mount and inspect the inner app -------------------------------------
step "Mounting DMG to inspect inner app"
ATTACH_OUT=$(hdiutil attach -nobrowse -noautoopen -noverify -readonly "$DMG" 2>&1)
MOUNT_POINT=$(print -r -- "$ATTACH_OUT" | awk -F'\t' '/Apple_HFS|Apple_APFS/ { print $NF }' | tail -1)
if [[ -z "$MOUNT_POINT" || ! -d "$MOUNT_POINT" ]]; then
    fail "could not mount DMG"
    print -r -- "$ATTACH_OUT" | sed 's/^/    /'
else
    pass "mounted at $MOUNT_POINT"

    if [[ -L "$MOUNT_POINT/Applications" ]]; then
        pass "Applications drop link present"
    else
        fail "no Applications link in the volume — the drag-to-install layout is missing"
    fi

    APP=$(print -rl -- "$MOUNT_POINT"/*.app(N) | head -1)
    if [[ -z "$APP" ]]; then
        fail "no .app bundle found in DMG"
    else
        step "Codesign verification (inner app: ${APP:t})"
        if codesign --verify --deep --strict --verbose=2 "$APP" >/dev/null 2>&1; then
            pass "app signature deep-valid"
        else
            fail "app signature invalid"
        fi

        step "Hardened runtime + trust chain (inner app)"
        CS_OUT=$(codesign -dvv "$APP" 2>&1)
        if print -r -- "$CS_OUT" | grep -q "flags=.*runtime"; then
            pass "hardened runtime enabled"
        else
            fail "hardened runtime NOT enabled — notarization would reject it"
        fi
        if print -r -- "$CS_OUT" | grep -q "Authority=Apple Root CA"; then
            pass "trust chain reaches Apple Root CA"
        else
            fail "incomplete trust chain"
        fi
        TEAM=$(print -r -- "$CS_OUT" | awk -F= '/^TeamIdentifier=/ { print $2 }')
        IDENT=$(print -r -- "$CS_OUT" | awk -F= '/^Identifier=/ { print $2 }')
        APP_AUTHORITY=$(print -r -- "$CS_OUT" | awk -F= '/^Authority=/ && !seen { print $2; seen = 1 }')
        print "    TeamIdentifier: $TEAM"
        print "    Bundle identifier: $IDENT"
        print "    Authority: $APP_AUTHORITY"
        print "    Version: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null) ($(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist" 2>/dev/null))"

        step "Gatekeeper assessment (inner app)"
        APP_SPCTL=$(spctl --assess --type execute --verbose=4 "$APP" 2>&1 || true)
        print -r -- "$APP_SPCTL" | sed 's/^/    /'
        case "$(gatekeeper_verdict "$APP_SPCTL")" in
            notarized)   pass "app accepted by Gatekeeper" ;;
            unnotarized) fail "app signed but NOT notarized" ;;
            *)           fail "app not accepted by Gatekeeper" ;;
        esac

        # Contents/Resources/bin is sealed as a *resource*, not nested code, so
        # --deep --strict never inspects the CLI there (Batty #0273), and the
        # broker agent is checked directly too. Each must be Developer ID (not
        # ad-hoc), the app's team and authority, hardened runtime, a secure
        # timestamp, and no @rpath dependencies.
        for rel_path in "Contents/MacOS/BrokerAgent" "Contents/Resources/bin/switchyard"; do
            step "Direct signature check: $rel_path"
            bin_path="$APP/$rel_path"
            if [[ ! -f "$bin_path" ]]; then
                fail "$rel_path missing from app bundle"
                continue
            fi

            CS_BIN_OUT=$(codesign -dvv "$bin_path" 2>&1)

            if print -r -- "$CS_BIN_OUT" | grep -q "flags=.*adhoc"; then
                fail "$rel_path is ad-hoc signed — not notarization-grade"
            else
                pass "$rel_path is not ad-hoc signed"
            fi

            BIN_TEAM=$(print -r -- "$CS_BIN_OUT" | awk -F= '/^TeamIdentifier=/ { print $2 }')
            if [[ -n "$TEAM" && "$BIN_TEAM" == "$TEAM" ]]; then
                pass "$rel_path TeamIdentifier matches the app's ($BIN_TEAM)"
            else
                fail "$rel_path TeamIdentifier is '$BIN_TEAM', expected the app's '$TEAM'"
            fi

            BIN_AUTHORITY=$(print -r -- "$CS_BIN_OUT" | awk -F= '/^Authority=/ && !seen { print $2; seen = 1 }')
            if [[ -n "$APP_AUTHORITY" && "$BIN_AUTHORITY" == "$APP_AUTHORITY" ]]; then
                pass "$rel_path Authority matches the app's ($BIN_AUTHORITY)"
            else
                fail "$rel_path Authority is '$BIN_AUTHORITY', expected the app's '$APP_AUTHORITY' — same team, wrong certificate type"
            fi

            if print -r -- "$CS_BIN_OUT" | grep -q "flags=.*runtime"; then
                pass "$rel_path hardened runtime enabled"
            else
                fail "$rel_path hardened runtime NOT enabled"
            fi

            if print -r -- "$CS_BIN_OUT" | grep -q "^Timestamp="; then
                pass "$rel_path carries a secure timestamp"
            else
                fail "$rel_path has no secure timestamp — the notary service rejects it"
            fi

            RPATH_COUNT=$(otool -L "$bin_path" 2>/dev/null | grep -c '@rpath')
            if [[ "$RPATH_COUNT" -eq 0 ]]; then
                pass "$rel_path has no @rpath dependencies"
            else
                fail "$rel_path has $RPATH_COUNT @rpath dependencies — will crash at launch outside Xcode"
            fi
        done
    fi
fi

# 9. Notarization history --------------------------------------------------
NOTARY_PROFILE="${SWITCHYARD_NOTARY_PROFILE:-sstools-notary}"
step "Recent notarization submissions (informational, profile $NOTARY_PROFILE)"
if HISTORY=$(xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" 2>/dev/null); then
    print -r -- "$HISTORY" | awk '/^    --|createdDate|name|status/' | sed 's/^/    /' | head -20
else
    print "    (skipped — keychain profile '$NOTARY_PROFILE' not configured on this machine)"
fi

# Summary ------------------------------------------------------------------
print
print "================================================================"
if [[ $FAILS -eq 0 ]]; then
    print "  RESULT: READY TO DISTRIBUTE — all checks passed"
    print "================================================================"
    exit 0
else
    print "  RESULT: NOT READY — $FAILS check(s) failed"
    if (( NOT_NOTARIZED )); then
        print "  The DMG is Developer ID-signed but not notarized. Expected for"
        print "  release.sh --no-notarize; a release DMG must come from release.sh."
    fi
    print "================================================================"
    exit 1
fi
