#!/usr/bin/env zsh
#
# sign-developer-id.sh [path/to/Switchyard.app] — re-sign an UNSIGNED Release
# build with the Developer ID Application identity, locally.
#
# With no argument it first runs scripts/make-release.sh and signs the app that
# produces. Output: build/Switchyard-<sha>-devid.app (the input is left as is).
#
# Why it is safe (docs/code-signing.md):
# - It only calls `codesign --sign <existing identity>`. Signing with an
#   identity already in the keychain never contacts Apple's account services,
#   so it cannot create, revoke or reissue a certificate. Revocation came from
#   Automatic signing inside xcodebuild; this script never runs xcodebuild
#   with signing on, and never passes -allowProvisioningUpdates.
# - Switchyard has no entitlements, so no provisioning profile is involved.
# - The only network call is Apple's timestamp server (--timestamp).
#
# It does NOT notarize. Notarization uploads the app to Apple, and is a
# separate, per-time decision (docs/code-signing.md, "Notarizing").
#
# Brennan or an agent may run it (2026-12-02): the first use may show a keychain prompt for
# the Developer ID private key ("Always Allow"). In a non-interactive shell the
# same prompt surfaces as errSecInternalComponent — a hard stop (AGENTS.md
# Rule 2), never something to retry around.
set -euo pipefail

REPO_ROOT="${0:A:h:h}"
cd "$REPO_ROOT"

TEAM_ID="XV8BAAVZ6V"
IDENTITY="Developer ID Application: Brennan Stehling ($TEAM_ID)"
STOP_WORDS=("No signing certificate" "private key is not installed" "errSecInternalComponent"
            "User interaction is not allowed" "revoke" "Revoke")

die() { print -u2 "sign-developer-id: $1"; exit 1; }

# 1. The identity must exist WITH its private key. Read-only check.
security find-identity -v -p codesigning | grep -qF "\"$IDENTITY\"" \
  || die "identity not found with a private key: $IDENTITY
  Check Keychain Access → login → My Certificates. Do not create or reissue a
  certificate to fix this — move the existing one from the other Mac as a .p12."

# 2. Input: an unsigned build, from make-release.sh unless given.
if [[ $# -ge 1 ]]; then
  SRC="${1%/}"
else
  scripts/make-release.sh release
  SRC="$(ls -td build/Switchyard-*.app | grep -v -- '-devid\.app$' | head -1)"
fi
[[ -d "$SRC/Contents/MacOS" ]] || die "not an app bundle: $SRC"
OUT="${SRC%.app}-devid.app"
rm -rf "$OUT"
ditto "$SRC" "$OUT"

sign() {
  local out
  if ! out=$(codesign --force --sign "$IDENTITY" --options runtime --timestamp "$@" 2>&1); then
    for w in $STOP_WORDS; do
      [[ "$out" == *"$w"* ]] && die "STOP (signing stop-word '$w'). Do not retry or change settings.
$out"
    done
    die "codesign failed:
$out"
  fi
}

# 3. Inside-out. `codesign --deep` never reaches Contents/Resources/bin, so the
#    nested Mach-Os are signed one by one, then the bundle (which signs
#    MacOS/Switchyard and seals the resources over the re-signed files).
NESTED=("Contents/MacOS/BrokerAgent" "Contents/Resources/bin/switchyard")
for n in $NESTED; do
  [[ -f "$OUT/$n" ]] || die "missing nested binary: $n"
  sign "$OUT/$n"
done
# #0736: embedded frameworks (Sparkle), inside-out as Sparkle documents: XPC
# services (Downloader.xpc keeps its entitlements), the helper app and
# executables (Updater.app, Autoupdate), then the framework. Each signed
# Mach-O is added to the verify list below.
FRAMEWORK_CODE=()
for fw in "$OUT"/Contents/Frameworks/*.framework(N); do
  version="$fw/Versions/$(readlink "$fw/Versions/Current")"
  for xpc in "$version"/XPCServices/*.xpc(N); do
    sign --preserve-metadata=entitlements "$xpc"
    FRAMEWORK_CODE+=("${xpc#$OUT/}")
  done
  for helper in "$version"/*.app(N) "$version"/*(N.x); do
    [[ "${helper:t}" == "${fw:t:r}" ]] && continue   # the framework's own binary: signed with it
    sign "$helper"
    FRAMEWORK_CODE+=("${helper#$OUT/}")
  done
  sign "$fw"
  FRAMEWORK_CODE+=("${fw#$OUT/}")
done
sign "$OUT"

# 4. Verify: bundle seal, then each Mach-O for authority, team, hardened
#    runtime and a secure timestamp.
codesign --verify --deep --strict "$OUT" 2>&1 || die "codesign --verify --strict rejects $OUT"
for m in "Contents/MacOS/Switchyard" $NESTED $FRAMEWORK_CODE; do
  info=$(codesign -dvv "$OUT/$m" 2>&1)
  [[ "$info" == *"Authority=$IDENTITY"* ]]   || die "$m: not signed by $IDENTITY"
  [[ "$info" == *"TeamIdentifier=$TEAM_ID"* ]] || die "$m: wrong team"
  [[ "$info" == *"(runtime)"* ]]              || die "$m: hardened runtime missing"
  [[ "$info" == *"Timestamp="* ]]             || die "$m: no secure timestamp"
  print "verify: ok  $m"
done

print "SIGNED: $OUT  (Developer ID, hardened runtime, timestamped; not notarized)"
print "Install: quit Switchyard, then replace /Applications/Switchyard.app with it (keep one copy)."
