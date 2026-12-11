#!/usr/bin/env zsh
# Emit a ready-to-paste Sparkle <item> for a built Switchyard DMG (#0737,
# adapted from Batty's scripts/appcast-item.sh).
#
# Every attribute is derived from the artifact itself — the app's
# CFBundleShortVersionString, CFBundleVersion and LSMinimumSystemVersion are
# read from the bundle *inside* the DMG, the length is the DMG's byte count,
# and the EdDSA signature is computed over the DMG with
# `sign_update --account Switchyard` (private key in the login keychain).
# Nothing is hand-typed: Batty's #0226 shipped a hand-typed sparkle:version
# that did not match the DMG, and clients saw "You're up to date" naming a
# newer version than the one they ran.
#
# Usage:
#   scripts/appcast-item.sh [--sign-update <path>] dist/Switchyard-<sha>.dmg
#
# The enclosure URL and release-notes link are derived from the version:
#   url:              https://switchyard.sstools.co/downloads/Switchyard-<X.Y.Z>.dmg
#   releaseNotesLink  https://switchyard.sstools.co/changelog.html#v<X-Y-Z>
# Copy the DMG to website/downloads/Switchyard-<X.Y.Z>.dmg before deploying.
#
#   --sign-update <path>   use this sign_update binary (default: the Sparkle
#                          SPM artifact; see find_sign_update)
#
# sign_update may show a keychain prompt for the "Switchyard" EdDSA key the
# first time ("Always Allow"). It is local only: nothing is uploaded.

set -euo pipefail

SCRIPT_DIR="${0:A:h}"
REPO_ROOT="${SCRIPT_DIR:h}"
source "$SCRIPT_DIR/release-common.sh"

SIGN_UPDATE=""
while (( $# )); do
    case "$1" in
        --sign-update) SIGN_UPDATE="${2:-}"; shift 2 ;;
        -h|--help)
            sed -n '2,/^set -euo/p' "$0" | sed '/^set -euo/d' | sed 's/^# \{0,1\}//'
            exit 0 ;;
        *) break ;;
    esac
done

DMG="${1:-}"
if [[ -z "$DMG" || ! -f "$DMG" ]]; then
    print -u2 "usage: scripts/appcast-item.sh [--sign-update <path>] <path/to/Switchyard-*.dmg>"
    exit 2
fi

[[ -n "$SIGN_UPDATE" ]] || SIGN_UPDATE=$(find_sign_update "$REPO_ROOT") || {
    print -u2 "error: sign_update not found. Run (cd YardKit && swift package resolve)"
    print -u2 "       so the Sparkle SPM artifacts are present, then retry."
    exit 1
}

# Read the version fields from the app bundle inside the DMG. Mount read-only,
# no-browse, on a random mountpoint; always detach on exit.
MOUNT_DIR=$(hdiutil attach "$DMG" -nobrowse -readonly -mountrandom /tmp \
    | awk -F'\t' '/\/tmp\// {print $NF; exit}')
if [[ -z "$MOUNT_DIR" || ! -d "$MOUNT_DIR" ]]; then
    print -u2 "error: failed to mount $DMG"
    exit 1
fi
trap 'hdiutil detach "$MOUNT_DIR" -quiet 2>/dev/null || true' EXIT

APP=$(print -rl -- "$MOUNT_DIR"/*.app(N) | head -1)
if [[ -z "$APP" || ! -d "$APP" ]]; then
    print -u2 "error: no .app found inside $DMG"
    exit 1
fi

PLIST="$APP/Contents/Info.plist"
SHORT_VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST" 2>/dev/null || true)
BUILD_VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PLIST" 2>/dev/null || true)
MIN_SYSTEM=$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$PLIST" 2>/dev/null || true)

if [[ -z "$SHORT_VERSION" || -z "$BUILD_VERSION" || -z "$MIN_SYSTEM" ]]; then
    print -u2 "error: could not read CFBundleShortVersionString, CFBundleVersion and"
    print -u2 "       LSMinimumSystemVersion from $PLIST"
    exit 1
fi

# sign_update prints: sparkle:edSignature="..." length="..."
SIG_LINE=$("$SIGN_UPDATE" --account Switchyard "$DMG")
ED_SIGNATURE=$(sign_update_signature "$SIG_LINE")
LENGTH=$(sign_update_length "$SIG_LINE")

if [[ -z "$ED_SIGNATURE" || -z "$LENGTH" ]]; then
    print -u2 "error: sign_update output not understood:"
    print -u2 "       $SIG_LINE"
    exit 1
fi

# Cross-check length against the actual file size.
ACTUAL_BYTES=$(stat -f '%z' "$DMG")
if [[ "$LENGTH" != "$ACTUAL_BYTES" ]]; then
    print -u2 "error: sign_update length ($LENGTH) != DMG byte size ($ACTUAL_BYTES)"
    exit 1
fi

PUBDATE=$(LC_ALL=C date -u +"%a, %d %b %Y 00:00:00 +0000")
appcast_item_xml "$SHORT_VERSION" "$BUILD_VERSION" "$MIN_SYSTEM" "$ED_SIGNATURE" "$LENGTH" "$PUBDATE"

print -u2 ""
print -u2 "Generated <item> for Switchyard ${SHORT_VERSION} (build ${BUILD_VERSION})."
print -u2 "  - Paste it as the FIRST <item> in website/appcast.xml (newest first)."
print -u2 "  - Copy the DMG to website/downloads/$(release_dmg_name "$SHORT_VERSION")."
print -u2 "  - Fill in the <description> release notes; add <article id=\"$(release_anchor "$SHORT_VERSION")\"> to changelog.html."
