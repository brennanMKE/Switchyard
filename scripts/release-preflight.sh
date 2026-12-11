#!/usr/bin/env zsh
# Walk the release-readiness gates (#0737, adapted from Batty's
# scripts/preflight.sh). Read-only: it builds nothing, signs nothing and
# uploads nothing. Build and tests are scripts/build.sh and scripts/test.sh
# (scripts/RELEASE.md step 2).
#
# Each gate prints one line:
#   [✓] description           — passing
#   [✗] description           — failing (causes non-zero exit)
#   [!] description           — warning (zero exit unless --strict)
#
# Flags:
#   --strict             warnings become failures
#   --allow-dirty        skip the "working tree clean" failure
#   --skip-ssh-check     don't SSH to the website host (photon)
#   --credentials-only   only "can this machine sign/notarize/publish a
#                        release right now": the Credential gates
#   SWITCHYARD_NOTARY_PROFILE=<name>  (env) notarytool keychain profile
#                        (default sstools-notary)
#   -h | --help          this help

set -uo pipefail

SCRIPT_DIR="${0:A:h}"
REPO_ROOT="${SCRIPT_DIR:h}"
source "$SCRIPT_DIR/release-common.sh"
source "$SCRIPT_DIR/website-target.sh"
PBXPROJ="$REPO_ROOT/Switchyard.xcodeproj/project.pbxproj"
SPARKLE_XCCONFIG="$REPO_ROOT/Support/Sparkle.xcconfig"
APPCAST="$REPO_ROOT/website/appcast.xml"
NOTARY_PROFILE="${SWITCHYARD_NOTARY_PROFILE:-sstools-notary}"
SIGN_IDENTITY="Developer ID Application: Brennan Stehling (XV8BAAVZ6V)"

STRICT=0
ALLOW_DIRTY=0
SKIP_SSH=0
CREDENTIALS_ONLY=0

for arg in "$@"; do
    case "$arg" in
        --strict) STRICT=1 ;;
        --allow-dirty) ALLOW_DIRTY=1 ;;
        --skip-ssh-check) SKIP_SSH=1 ;;
        --credentials-only) CREDENTIALS_ONLY=1 ;;
        -h|--help)
            sed -n '2,/^set -uo/p' "$0" | sed '/^set -uo/d' | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *) print -u2 "release-preflight: unknown flag $arg"; exit 2 ;;
    esac
done

FAILS=0
WARNS=0
section() { print "\n== $1"; }
pass() { print "  [✓] $1"; }
fail() { print "  [✗] $1"; FAILS=$((FAILS + 1)); }
warn() {
    if (( STRICT )); then
        fail "$1 (--strict)"
    else
        print "  [!] $1"; WARNS=$((WARNS + 1))
    fi
}

# --- Credential gates ----------------------------------------------------------

section "Credential gates"

if security find-identity -v -p codesigning 2>/dev/null | grep -qF "\"$SIGN_IDENTITY\""; then
    pass "signing identity present with its private key: $SIGN_IDENTITY"
else
    fail "signing identity missing: $SIGN_IDENTITY (move the existing one as a .p12; never reissue — docs/code-signing.md)"
fi

if xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
    pass "notarytool keychain profile '$NOTARY_PROFILE' works"
else
    fail "notarytool keychain profile '$NOTARY_PROFILE' missing or invalid (this Mac: SWITCHYARD_NOTARY_PROFILE=Batty-notary)"
fi

if SIGN_UPDATE=$(find_sign_update "$REPO_ROOT"); then
    pass "Sparkle sign_update: ${SIGN_UPDATE#$REPO_ROOT/}"
else
    fail "Sparkle sign_update not found — run (cd YardKit && swift package resolve)"
fi

SU_KEY=$(sed -nE 's/^SU_PUBLIC_ED_KEY = (.+)$/\1/p' "$SPARKLE_XCCONFIG" 2>/dev/null | head -1)
if [[ -n "$SU_KEY" ]]; then
    pass "SU_PUBLIC_ED_KEY set in Support/Sparkle.xcconfig"
else
    fail "SU_PUBLIC_ED_KEY empty in Support/Sparkle.xcconfig — updates would be off (#0736)"
fi

for tool in create-dmg fileicon; do
    if command -v "$tool" >/dev/null 2>&1; then
        pass "$tool installed"
    else
        fail "$tool not installed — brew install $tool"
    fi
done

if (( CREDENTIALS_ONLY )); then
    section "Summary"
    print "  $FAILS failure(s), $WARNS warning(s)"
    (( FAILS > 0 )) && exit 1
    exit 0
fi

# --- Version gates -------------------------------------------------------------

section "Version gates"

if VERSION=$(marketing_version "$PBXPROJ"); then
    pass "MARKETING_VERSION $VERSION, the same in every target"
else
    fail "MARKETING_VERSION differs between targets in project.pbxproj (#0226)"
    VERSION=""
fi

NEWEST_SHORT=$(appcast_newest_attr "$APPCAST" 'sparkle:shortVersionString')
if [[ -z "$NEWEST_SHORT" ]]; then
    pass "appcast has no prior shortVersionString (first release)"
elif [[ -n "$VERSION" ]]; then
    case "$(ver_cmp "$VERSION" "$NEWEST_SHORT")" in
        1)  pass "MARKETING_VERSION $VERSION > newest released $NEWEST_SHORT" ;;
        0)  warn "MARKETING_VERSION ($VERSION) equals the newest appcast item — bump it before the next release (fine right after pasting this release's item)" ;;
        *)  fail "MARKETING_VERSION ($VERSION) is lower than the newest released $NEWEST_SHORT" ;;
    esac
fi

CANDIDATE_BUILD="$(release_build_number)"
NEWEST_BUILD="$(newest_appcast_build "$REPO_ROOT")"
if [[ -z "$NEWEST_BUILD" ]]; then
    pass "appcast has no prior sparkle:version (first release)"
elif build_number_is_newer "$CANDIDATE_BUILD" "$NEWEST_BUILD"; then
    pass "a build now ($CANDIDATE_BUILD) is newer than the newest sparkle:version ($NEWEST_BUILD)"
else
    fail "a build now ($CANDIDATE_BUILD) would not be newer than sparkle:version $NEWEST_BUILD — check the clock"
fi

# --- Website gates -------------------------------------------------------------

section "Website gates"

if [[ -s "$REPO_ROOT/website/index.html" ]]; then
    pass "website/index.html exists and is non-empty"
else
    fail "website/index.html missing or empty"
fi

if [[ -f "$APPCAST" ]]; then
    if xmllint --noout "$APPCAST" 2>/dev/null; then
        pass "website/appcast.xml is valid XML"
    else
        fail "website/appcast.xml fails XML validation"
    fi
else
    fail "website/appcast.xml missing"
fi

# Appcast <-> DMG consistency gate (Batty #0226): the advertised attributes
# must match the artifact they point at. The newest item's DMG, if present
# under website/downloads/, is mounted read-only and its real version fields
# and byte length are compared to the sparkle:* attributes; the enclosure URL
# and release-notes anchor must be the ones the version implies. Warn-level,
# as Batty's: shipped items are history and the hard guarantee lives in
# release.sh + appcast-item.sh; --strict promotes these to failures.
if [[ -f "$APPCAST" ]]; then
    A_SHORT=$(appcast_newest_attr "$APPCAST" 'sparkle:shortVersionString')
    A_BUILD=$(appcast_newest_attr "$APPCAST" 'sparkle:version')
    A_LENGTH=$(appcast_newest_attr "$APPCAST" 'length')
    A_URL=$(appcast_newest_attr "$APPCAST" 'url')
    if [[ -z "$A_SHORT" ]]; then
        pass "appcast has no items to cross-check"
    else
        DMG_NAME="$(release_dmg_name "$A_SHORT")"
        DMG_LOCAL="$REPO_ROOT/website/downloads/$DMG_NAME"
        if [[ "$A_URL" == "$(release_dmg_url "$A_SHORT")" ]]; then
            pass "appcast enclosure url is $A_URL"
        else
            warn "appcast enclosure url ($A_URL) != $(release_dmg_url "$A_SHORT")"
        fi
        ANCHOR="$(release_anchor "$A_SHORT")"
        if grep -q "id=\"$ANCHOR\"" "$REPO_ROOT/website/changelog.html" 2>/dev/null; then
            pass "changelog.html has <article id=\"$ANCHOR\"> for releaseNotesLink"
        else
            warn "changelog.html has no id=\"$ANCHOR\" — the release-notes link would land at the top"
        fi
        if [[ ! -f "$DMG_LOCAL" ]]; then
            warn "newest appcast item is $A_SHORT but website/downloads/$DMG_NAME is absent — cannot cross-check"
        else
            BYTES=$(stat -f '%z' "$DMG_LOCAL")
            if [[ "$BYTES" == "$A_LENGTH" ]]; then
                pass "appcast length matches $DMG_NAME ($BYTES bytes)"
            else
                warn "appcast length ($A_LENGTH) != $DMG_NAME byte size ($BYTES)"
            fi
            MP=$(hdiutil attach "$DMG_LOCAL" -nobrowse -readonly -mountrandom /tmp 2>/dev/null \
                | awk -F'\t' '/\/tmp\// {print $NF; exit}')
            if [[ -n "$MP" && -d "$MP" ]]; then
                APP_IN=$(print -rl -- "$MP"/*.app(N) | head -1)
                if [[ -n "$APP_IN" ]]; then
                    D_SHORT=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_IN/Contents/Info.plist" 2>/dev/null)
                    D_BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_IN/Contents/Info.plist" 2>/dev/null)
                    if [[ "$D_SHORT" == "$A_SHORT" ]]; then
                        pass "DMG CFBundleShortVersionString matches appcast ($A_SHORT)"
                    else
                        warn "DMG CFBundleShortVersionString ($D_SHORT) != appcast sparkle:shortVersionString ($A_SHORT) (#0226)"
                    fi
                    if [[ "$D_BUILD" == "$A_BUILD" ]]; then
                        pass "DMG CFBundleVersion matches appcast ($A_BUILD)"
                    else
                        warn "DMG CFBundleVersion ($D_BUILD) != appcast sparkle:version ($A_BUILD) (#0226)"
                    fi
                else
                    warn "no .app inside $DMG_NAME — cannot verify versions"
                fi
                hdiutil detach "$MP" -quiet 2>/dev/null || true
            else
                warn "could not mount $DMG_NAME for version cross-check"
            fi
        fi
    fi
fi

pass "website deploy target: $SWITCHYARD_WEBSITE_HOST:$SWITCHYARD_WEBSITE_PATH"
if (( SKIP_SSH )); then
    pass "SSH liveness skipped (--skip-ssh-check)"
elif ssh -o ConnectTimeout=5 -o BatchMode=yes "$SWITCHYARD_WEBSITE_HOST" \
        test -d "$SWITCHYARD_WEBSITE_PATH" 2>/dev/null; then
    pass "ssh to $SWITCHYARD_WEBSITE_HOST works and $SWITCHYARD_WEBSITE_PATH exists"
else
    warn "ssh to $SWITCHYARD_WEBSITE_HOST failed or $SWITCHYARD_WEBSITE_PATH missing; deploy-website.sh will fail too"
fi

# --- Workspace gate --------------------------------------------------------------

section "Workspace gate"

DIRTY=$(git -C "$REPO_ROOT" status --porcelain)
if [[ -z "$DIRTY" ]]; then
    pass "working tree is clean"
else
    DIRTY_PATHS=$(print -r -- "$DIRTY" | sed 's/^...//' | awk -F' -> ' '{print $NF}')
    NON_WEBSITE=$(print -r -- "$DIRTY_PATHS" | grep -v '^website/' || true)
    if [[ -z "$NON_WEBSITE" ]]; then
        pass "working tree dirty only under website/ (release prep — expected)"
    elif (( ALLOW_DIRTY )); then
        warn "working tree dirty (--allow-dirty given)"
    else
        fail "working tree is not clean outside website/ — commit or stash first"
    fi
fi

# --- Summary -------------------------------------------------------------------

section "Summary"
print "  $FAILS failure(s), $WARNS warning(s)"
(( FAILS > 0 )) && exit 1
exit 0
