#!/bin/zsh
# test-release-scripts.sh — #0737: the release pipeline's version and URL
# logic, checked without signing, notarizing or the keychain. Loads the pure
# helpers from release-common.sh and checks each, then runs appcast-item.sh
# end to end against a tiny DMG with a stand-in sign_update.
set -euo pipefail

SCRIPTS="${0:A:h}"
REPO="${SCRIPTS:h}"
source "$SCRIPTS/release-common.sh"

failures=0
checks=0
check() {   # check <description> <actual> <expected>
  checks=$(( checks + 1 ))
  if [[ "$2" == "$3" ]]; then print -r -- "  ok   $1"; else print -r -- "  FAIL $1: got '$2', expected '$3'"; failures=$(( failures + 1 )); fi
}
rc_of() { "$@" >/dev/null 2>&1 && print 0 || print 1; }

WORK="$REPO/build/test-release-scripts-$$"
MOUNT=""
cleanup() {
  [[ -n "$MOUNT" && -d "$MOUNT" ]] && hdiutil detach "$MOUNT" -quiet 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT
mkdir -p "$WORK"

# --- URLs and anchors -------------------------------------------------------
check "anchor for 0.5.0" "$(release_anchor 0.5.0)" "v0-5-0"
check "anchor for 1.10.2" "$(release_anchor 1.10.2)" "v1-10-2"
check "website DMG name" "$(release_dmg_name 0.5.0)" "Switchyard-0.5.0.dmg"
check "enclosure url" "$(release_dmg_url 0.5.0)" "https://switchyard.sstools.co/downloads/Switchyard-0.5.0.dmg"
check "release notes link" "$(release_notes_url 0.5.0)" "https://switchyard.sstools.co/changelog.html#v0-5-0"

# --- MARKETING_VERSION --------------------------------------------------------
check "the project's MARKETING_VERSION" "$(marketing_version "$REPO/Switchyard.xcodeproj/project.pbxproj")" "0.5.0"
printf '\t\t\t\tMARKETING_VERSION = 0.5.0;\n\t\t\t\tMARKETING_VERSION = 0.5.0;\n' > "$WORK/same.pbxproj"
check "agreeing targets give the version" "$(marketing_version "$WORK/same.pbxproj")" "0.5.0"
printf '\t\t\t\tMARKETING_VERSION = 0.5.0;\n\t\t\t\tMARKETING_VERSION = 0.4.9;\n' > "$WORK/drift.pbxproj"
check "drifting targets fail" "$(rc_of marketing_version "$WORK/drift.pbxproj")" 1
: > "$WORK/none.pbxproj"
check "no MARKETING_VERSION fails" "$(rc_of marketing_version "$WORK/none.pbxproj")" 1

# --- Version ordering ---------------------------------------------------------
check "0.5.0 > 0.4.9" "$(ver_cmp 0.5.0 0.4.9)" 1
check "0.5.0 = 0.5.0" "$(ver_cmp 0.5.0 0.5.0)" 0
check "0.5.0 < 0.10.0 (numeric, not lexical)" "$(ver_cmp 0.5.0 0.10.0)" -1
check "1.0 = 1.0.0" "$(ver_cmp 1.0 1.0.0)" 0
check "a build is newer than an empty appcast" "$(rc_of build_number_is_newer 202612101800 '')" 0
check "a later build is newer" "$(rc_of build_number_is_newer 202612101801 202612101800)" 0
check "the same build is not newer" "$(rc_of build_number_is_newer 202612101800 202612101800)" 1
check "build number is 12 digits" "$(release_build_number | grep -cE '^[0-9]{12}$')" 1

# --- Appcast parsing -----------------------------------------------------------
check "the shipped appcast has no items" "$(appcast_newest_attr "$REPO/website/appcast.xml" sparkle:version)" ""
check "a missing appcast has no items" "$(appcast_newest_attr "$WORK/absent.xml" sparkle:version)" ""

SIG_LINE='sparkle:edSignature="QUJDRA+/=" length="12345"'
check "signature parsed from sign_update" "$(sign_update_signature "$SIG_LINE")" "QUJDRA+/="
check "length parsed from sign_update" "$(sign_update_length "$SIG_LINE")" "12345"

ITEM="$(appcast_item_xml 0.5.0 202612101800 26.5 'QUJDRA+/=' 12345 'Thu, 10 Dec 2026 00:00:00 +0000')"
# Paste the item into a copy of the real appcast, as the release step does.
print -r -- "$ITEM" > "$WORK/item.xml"
ITEM_FILE="$WORK/item.xml" perl -0777 -pe 'BEGIN { $i = do { local $/; open my $f, "<", $ENV{ITEM_FILE}; <$f> } } s#(\s*</channel>)#\n$i$1#' \
  "$REPO/website/appcast.xml" > "$WORK/appcast.xml"
check "the pasted appcast is well-formed XML" "$(rc_of xmllint --noout "$WORK/appcast.xml")" 0
check "pasted: newest shortVersionString" "$(appcast_newest_attr "$WORK/appcast.xml" sparkle:shortVersionString)" "0.5.0"
check "pasted: newest sparkle:version" "$(appcast_newest_attr "$WORK/appcast.xml" sparkle:version)" "202612101800"
check "pasted: enclosure url" "$(appcast_newest_attr "$WORK/appcast.xml" url)" "https://switchyard.sstools.co/downloads/Switchyard-0.5.0.dmg"
check "pasted: length" "$(appcast_newest_attr "$WORK/appcast.xml" length)" "12345"
check "pasted: minimumSystemVersion" "$(xmllint --xpath 'string(//item/*[local-name()="minimumSystemVersion"])' "$WORK/appcast.xml")" "26.5"
check "pasted: releaseNotesLink" "$(xmllint --xpath 'string(//item/*[local-name()="releaseNotesLink"])' "$WORK/appcast.xml")" \
  "https://switchyard.sstools.co/changelog.html#v0-5-0"
check "pasted: enclosure type" "$(xmllint --xpath 'string(//item/enclosure/@type)' "$WORK/appcast.xml")" "application/octet-stream"

# --- appcast-item.sh end to end -----------------------------------------------
# A volume holding Fake.app with the three Info.plist keys the script reads,
# and a stand-in sign_update that records its arguments and reports the real
# length, as Sparkle's does.
mkdir -p "$WORK/vol/Switchyard.app/Contents"
/usr/libexec/PlistBuddy -c 'Add :CFBundleShortVersionString string 0.5.0' \
  -c 'Add :CFBundleVersion string 202612101800' \
  -c 'Add :LSMinimumSystemVersion string 26.5' "$WORK/vol/Switchyard.app/Contents/Info.plist" >/dev/null
hdiutil create -quiet -volname Switchyard -srcfolder "$WORK/vol" -format UDZO "$WORK/test.dmg"
cat > "$WORK/sign_update" <<'FAKE'
#!/bin/zsh
print -r -- "$*" > "${0:h}/sign_update.args"
print -r -- "sparkle:edSignature=\"RkFLRVNJRw==\" length=\"$(stat -f %z "${@[-1]}")\""
FAKE
chmod +x "$WORK/sign_update"
OUT="$("$SCRIPTS/appcast-item.sh" --sign-update "$WORK/sign_update" "$WORK/test.dmg" 2>/dev/null)"
check "sign_update ran with --account Switchyard" "$(cat "$WORK/sign_update.args")" "--account Switchyard $WORK/test.dmg"
print -r -- "$OUT" > "$WORK/out.xml"
ITEM_FILE="$WORK/out.xml" perl -0777 -pe 'BEGIN { $i = do { local $/; open my $f, "<", $ENV{ITEM_FILE}; <$f> } } s#(\s*</channel>)#\n$i$1#' \
  "$REPO/website/appcast.xml" > "$WORK/appcast2.xml"
check "script item: well-formed when pasted" "$(rc_of xmllint --noout "$WORK/appcast2.xml")" 0
check "script item: version from the DMG's app" "$(appcast_newest_attr "$WORK/appcast2.xml" sparkle:version)" "202612101800"
check "script item: length is the DMG's bytes" "$(appcast_newest_attr "$WORK/appcast2.xml" length)" "$(stat -f %z "$WORK/test.dmg")"
check "script item: signature from sign_update" "$(appcast_newest_attr "$WORK/appcast2.xml" sparkle:edSignature)" "RkFLRVNJRw=="
check "script item: minimumSystemVersion from LSMinimumSystemVersion" \
  "$(xmllint --xpath 'string(//item/*[local-name()="minimumSystemVersion"])' "$WORK/appcast2.xml")" "26.5"
check "script item: pubDate is RFC 822" "$(xmllint --xpath 'string(//item/pubDate)' "$WORK/appcast2.xml" | grep -cE '^[A-Z][a-z]{2}, [0-9]{2} [A-Z][a-z]{2} [0-9]{4} 00:00:00 \+0000$')" 1
check "script item: nothing left mounted" "$(hdiutil info 2>/dev/null | grep -c "$WORK" || true)" 0

# A wrong length from sign_update is refused.
cat > "$WORK/sign_update_bad" <<'FAKE'
#!/bin/zsh
print -r -- 'sparkle:edSignature="RkFLRVNJRw==" length="1"'
FAKE
chmod +x "$WORK/sign_update_bad"
check "a length that is not the DMG's is refused" "$(rc_of "$SCRIPTS/appcast-item.sh" --sign-update "$WORK/sign_update_bad" "$WORK/test.dmg")" 1

if (( failures == 0 )); then
  print -r -- "RELEASE SCRIPTS TEST PASSED ($checks checks)"
else
  print -r -- "RELEASE SCRIPTS TEST FAILED ($failures of $checks checks)"
  exit 1
fi
