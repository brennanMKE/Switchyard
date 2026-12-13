#!/usr/bin/env zsh
# Build, sign, notarize, and package Switchyard.app for distribution (#0737,
# adapted from Batty's scripts/release.sh).
#
# Produces dist/Switchyard-<sha>.dmg with a drag-to-Applications layout,
# Developer ID-signed and notarized so Gatekeeper accepts it on first launch
# without right-click bypass, then prints the appcast <item> for it.
#
#   make-release.sh release   unsigned Release build, build number stamped
#   sign-developer-id.sh      Developer ID, hardened runtime, inside-out
#   version check             bundle versions vs MARKETING_VERSION + appcast
#   create-dmg                styled DMG, then codesign the DMG
#   notarytool submit --wait  UPLOADS TO APPLE — Brennan's go-ahead each time
#   stapler staple/validate   then spctl, as a recipient's Mac would
#
# Usage:
#   scripts/release.sh                 # the full release, notarization included
#   scripts/release.sh --no-notarize   # every local step, stops before the
#                                      # upload: dist/Switchyard-<sha>-unnotarized.dmg
#   SWITCHYARD_NOTARY_PROFILE=<name>   notarytool keychain profile
#                                      (default sstools-notary)
#
# An agent may run --no-notarize (local build + local Developer ID signing,
# docs/code-signing.md). The full run uploads to Apple's notary service and is
# never run by an agent without Brennan's go-ahead for that run.

set -euo pipefail

SCRIPT_DIR="${0:A:h}"
REPO_ROOT="${SCRIPT_DIR:h}"
cd "$REPO_ROOT"
source "$SCRIPT_DIR/release-common.sh"

APP_NAME="Switchyard"
BUILD_DIR="$REPO_ROOT/build"
DIST_DIR="$REPO_ROOT/dist"
STAGING="$BUILD_DIR/release-dmg-staging"
NOTARY_PROFILE="${SWITCHYARD_NOTARY_PROFILE:-sstools-notary}"
TEAM_ID="XV8BAAVZ6V"
SIGN_IDENTITY="Developer ID Application: Brennan Stehling ($TEAM_ID)"

NOTARIZE=1
for arg in "$@"; do
    case "$arg" in
        --no-notarize) NOTARIZE=0 ;;
        -h|--help)
            sed -n '2,/^set -euo/p' "$0" | sed '/^set -euo/d' | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            print -u2 "error: unknown flag $arg"
            exit 1
            ;;
    esac
done

# --- Preflight ---------------------------------------------------------------

if ! command -v create-dmg >/dev/null 2>&1; then
    print -u2 "error: create-dmg not installed. Run: brew install create-dmg"
    exit 1
fi

if ! command -v fileicon >/dev/null 2>&1; then
    print -u2 "error: fileicon not installed. Run: brew install fileicon"
    exit 1
fi

if ! security find-identity -p codesigning -v | grep -qF "\"$SIGN_IDENTITY\""; then
    print -u2 "error: signing identity not found with its private key in the keychain:"
    print -u2 "       $SIGN_IDENTITY"
    print -u2 "       Do not create or reissue a certificate to fix this (docs/code-signing.md)."
    exit 1
fi

if (( NOTARIZE )) && ! xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
    print -u2 "error: notarytool keychain profile '$NOTARY_PROFILE' missing or invalid."
    print -u2 "       Create it with Batty's scripts/setup-keys.sh (it is shared by every sstools app)"
    print -u2 "       Set one up via:"
    print -u2 "         xcrun notarytool store-credentials \"$NOTARY_PROFILE\" \\"
    print -u2 "           --key ~/.appstoreconnect/AuthKey_<KEY_ID>.p8 \\"
    print -u2 "           --key-id <KEY_ID> \\"
    print -u2 "           --issuer <ISSUER_UUID>"
    exit 1
fi

EXPECTED_SHORT="$(marketing_version "$REPO_ROOT/Switchyard.xcodeproj/project.pbxproj")" || {
    print -u2 "error: MARKETING_VERSION differs between targets in project.pbxproj — make them agree"
    exit 1
}
NEWEST_SHORT="$(appcast_newest_attr "$REPO_ROOT/website/appcast.xml" 'sparkle:shortVersionString')"
if [[ -n "$NEWEST_SHORT" && "$(ver_cmp "$EXPECTED_SHORT" "$NEWEST_SHORT")" != 1 ]]; then
    print -u2 "error: MARKETING_VERSION $EXPECTED_SHORT is not greater than the newest appcast item ($NEWEST_SHORT)."
    print -u2 "       Bump it before releasing (Batty #0226)."
    exit 1
fi

if [[ -n "$(git status --porcelain)" ]]; then
    if (( NOTARIZE )); then
        print -u2 "error: working tree is not clean — a notarized release must be built from a commit."
        git status --short >&2
        exit 1
    fi
    print "note: working tree is dirty; the --no-notarize artifact is stamped -dirty"
fi

mode="release (notarize with profile $NOTARY_PROFILE)"
(( NOTARIZE )) || mode="--no-notarize (every local step; nothing is uploaded)"
print "==> Switchyard $EXPECTED_SHORT — $mode"

# --- Build (unsigned) and sign (Developer ID) --------------------------------

mkdir -p "$BUILD_DIR" "$DIST_DIR"
MAKE_LOG="$BUILD_DIR/release-make.log"
print "==> Building the unsigned Release app (scripts/make-release.sh release; log $MAKE_LOG)"
if ! "$SCRIPT_DIR/make-release.sh" release > "$MAKE_LOG" 2>&1; then
    tail -30 "$MAKE_LOG" >&2
    print -u2 "error: make-release.sh failed (full log: $MAKE_LOG)"
    exit 1
fi
UNSIGNED_APP="$REPO_ROOT/$(awk '/^artifact: / { print $2 }' "$MAKE_LOG" | tail -1)"
SHA="$(awk '/^sha: / { print $2 }' "$MAKE_LOG" | tail -1)"
[[ -d "$UNSIGNED_APP" && -n "$SHA" ]] || { print -u2 "error: make-release.sh reported no artifact (log: $MAKE_LOG)"; exit 1; }
print "    built: ${UNSIGNED_APP#$REPO_ROOT/}"

print "==> Signing with Developer ID (scripts/sign-developer-id.sh)"
"$SCRIPT_DIR/sign-developer-id.sh" "$UNSIGNED_APP"
APP_PATH="${UNSIGNED_APP%.app}-devid.app"
[[ -d "$APP_PATH" ]] || { print -u2 "error: signed app not found at $APP_PATH"; exit 1; }

# Version-consistency gate (Batty #0226): the *built* bundle must carry the
# versions the appcast will advertise, before it is packaged and notarized.
ACTUAL_SHORT=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist")
ACTUAL_BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_PATH/Contents/Info.plist")
if [[ "$ACTUAL_SHORT" != "$EXPECTED_SHORT" ]]; then
    print -u2 "error: built CFBundleShortVersionString ($ACTUAL_SHORT) != MARKETING_VERSION ($EXPECTED_SHORT)"
    exit 1
fi
NEWEST_BUILD="$(newest_appcast_build "$REPO_ROOT")"
if ! build_number_is_newer "$ACTUAL_BUILD" "$NEWEST_BUILD"; then
    print -u2 "error: build number $ACTUAL_BUILD is not greater than the newest sparkle:version ($NEWEST_BUILD)"
    print -u2 "       in website/appcast.xml or main's copy of it. Sparkle would not offer this build."
    exit 1
fi
print "==> Version check: $ACTUAL_SHORT (build $ACTUAL_BUILD) matches MARKETING_VERSION; newer than the appcast (${NEWEST_BUILD:-no items})"

# Sparkle updates are on only when both keys reached the Release Info.plist (#0736).
for key in SUFeedURL SUPublicEDKey; do
    value=$(/usr/libexec/PlistBuddy -c "Print :$key" "$APP_PATH/Contents/Info.plist" 2>/dev/null || true)
    if [[ -z "$value" ]]; then
        print -u2 "error: $key is empty in the built Info.plist — Check for Updates… would be off (#0736)"
        exit 1
    fi
done
print "==> Sparkle keys present (SUFeedURL, SUPublicEDKey)"

APP_ICON="$APP_PATH/Contents/Resources/AppIcon.icns"
if [[ ! -f "$APP_ICON" ]]; then
    print -u2 "error: AppIcon.icns not found at $APP_ICON"
    exit 1
fi

# --- DMG ---------------------------------------------------------------------

# Build/sign/notarize/staple all happen against a fixed-name DMG that matches
# the volume name. Reason (Batty): when the DMG filename and --volname differ,
# macOS can silently rename the file on disk to match the volume during the
# notarytool round trip — which then breaks the next step. Keeping name ==
# volname avoids the rename; the sha goes on by renaming once, at the end.
WORK_DMG="$DIST_DIR/$APP_NAME.dmg"
if (( NOTARIZE )); then
    DMG_PATH="$DIST_DIR/$APP_NAME-$SHA.dmg"
else
    DMG_PATH="$DIST_DIR/$APP_NAME-$SHA-unnotarized.dmg"
fi

# The volume holds Switchyard.app under its real name, not the -devid build name.
rm -rf "$STAGING"
mkdir -p "$STAGING"
ditto "$APP_PATH" "$STAGING/$APP_NAME.app"

print "==> Creating DMG: $WORK_DMG"
rm -f "$WORK_DMG" "$DMG_PATH"
# create-dmg's Finder AppleScript layout step can fail with "Can't get disk"
# (-1728) when Finder can't see the hidden mount; retry once unstyled.
create_release_dmg() {
    create-dmg \
        --volname "$APP_NAME" \
        --volicon "$APP_ICON" \
        --window-pos 200 120 \
        --window-size 600 400 \
        --icon-size 100 \
        --icon "$APP_NAME.app" 175 190 \
        --hide-extension "$APP_NAME.app" \
        --app-drop-link 425 190 \
        --no-internet-enable \
        "$@" \
        "$WORK_DMG" \
        "$STAGING"
}
if ! create_release_dmg; then
    print -u2 "warning: styled DMG failed; retrying without the Finder layout (--skip-jenkins)"
    rm -f "$DIST_DIR"/rw.*.dmg(N) "$WORK_DMG"
    if ! create_release_dmg --skip-jenkins; then
        rm -f "$DIST_DIR"/rw.*.dmg(N) "$WORK_DMG"
        print -u2 "error: create-dmg failed twice"
        exit 1
    fi
fi

print "==> Signing DMG"
codesign --force --sign "$SIGN_IDENTITY" --timestamp "$WORK_DMG"
codesign --verify --verbose=2 "$WORK_DMG"

# --- Notarize ----------------------------------------------------------------

if (( NOTARIZE )); then
    print "==> Submitting for notarization (this can take several minutes)"
    NOTARY_LOG="$DIST_DIR/notarytool-$SHA.log"
    xcrun notarytool submit "$WORK_DMG" \
        --keychain-profile "$NOTARY_PROFILE" \
        --wait 2>&1 | tee "$NOTARY_LOG"
    if ! grep -q "status: Accepted" "$NOTARY_LOG"; then
        SUBMISSION_ID=$(awk '/^  id: / { print $2; exit }' "$NOTARY_LOG")
        print -u2 "error: notarization was not Accepted. Read Apple's log:"
        print -u2 "         xcrun notarytool log ${SUBMISSION_ID:-<submission-id>} --keychain-profile $NOTARY_PROFILE"
        exit 1
    fi

    print "==> Stapling notarization ticket"
    xcrun stapler staple "$WORK_DMG"
    xcrun stapler validate "$WORK_DMG"

    print "==> Verifying Gatekeeper acceptance"
    spctl -a -t open --context context:primary-signature -vv "$WORK_DMG"
else
    print "==> --no-notarize: stopping before notarytool submit (nothing uploaded)"
fi

print "==> Tagging final artifact with git sha"
mv "$WORK_DMG" "$DMG_PATH"

# fileicon writes only extended attributes (com.apple.ResourceFork +
# com.apple.FinderInfo) and leaves the image's data fork untouched, so the
# DMG's signature and stapled ticket stay valid.
print "==> Setting DMG file icon"
fileicon set "$DMG_PATH" "$APP_ICON"

# --- Cleanup -----------------------------------------------------------------

# Keep exactly one copy of the built app on disk (CLAUDE.md): SMAppService and
# LaunchServices key on the bundle id, and a stray Release Switchyard.app in
# build/ registers beside the installed one. The DMG is the distributable.
print "==> Removing the intermediate apps and archive from build/"
rm -rf "$UNSIGNED_APP" "$APP_PATH" "$STAGING" \
    "$BUILD_DIR/Switchyard.xcarchive" "$BUILD_DIR/release-export"

print
print "Done. Distributable at:"
print "  $DMG_PATH"
print "  Version: $ACTUAL_SHORT  Build number: $ACTUAL_BUILD"
print

if (( ! NOTARIZE )); then
    print "NOT NOTARIZED. Check it locally (Gatekeeper rejects it until notarized):"
    print "  scripts/verify-dmg.sh $DMG_PATH"
    exit 0
fi

# A ready-to-paste appcast <item> derived from the artifact itself (Batty
# #0226). Best-effort: if the Sparkle key is not available the release still
# succeeded — run scripts/appcast-item.sh later.
print "==> Appcast item for website/appcast.xml (paste as the first <item>):"
print
if ! "$SCRIPT_DIR/appcast-item.sh" "$DMG_PATH"; then
    print -u2 "note: could not generate the appcast item; run scripts/appcast-item.sh \"$DMG_PATH\" manually."
fi
print
print "Next (scripts/RELEASE.md): verify-dmg.sh, copy to website/downloads/$(release_dmg_name "$ACTUAL_SHORT"),"
print "paste the <item>, changelog, deploy-website.sh, tag-release.sh, gh release create."
