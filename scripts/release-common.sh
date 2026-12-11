# release-common.sh — sourced, not run (#0737). Shared by release.sh,
# appcast-item.sh, release-preflight.sh and tag-release.sh, as Batty's
# build-number.sh is. Pure functions only: no side effects when sourced, so
# scripts/test-release-scripts.sh can load and check each one.

SWITCHYARD_SITE="https://switchyard.sstools.co"

# MARKETING_VERSION from the project. Switchyard has no App.xcconfig: the value
# lives in project.pbxproj, once per target configuration. Prints it when every
# occurrence agrees; prints nothing (and fails) when they drift, which is the
# #0226 failure Batty's preflight exists to stop.
marketing_version() {
    local pbxproj="$1"
    local -a values
    values=(${(f)"$(grep -E '^[[:space:]]*MARKETING_VERSION = ' "$pbxproj" \
        | sed -E 's/.*MARKETING_VERSION = "?([^";]+)"?;.*/\1/' | sort -u)"})
    (( ${#values} == 1 )) || return 1
    print -r -- "$values[1]"
}

# 0.5.0 → v0-5-0, the changelog.html article id and the appcast anchor.
release_anchor() { print -r -- "v${1//./-}"; }

release_dmg_name() { print -r -- "Switchyard-$1.dmg"; }
release_dmg_url() { print -r -- "$SWITCHYARD_SITE/downloads/$(release_dmg_name "$1")"; }
release_notes_url() { print -r -- "$SWITCHYARD_SITE/changelog.html#$(release_anchor "$1")"; }

# The release build number: UTC YYYYMMDDHHMM. make-release.sh stamps the same
# form into CFBundleVersion (#0701); Sparkle compares it as sparkle:version.
release_build_number() { date -u +%Y%m%d%H%M; }

# First value of attribute $2 in appcast $1, XML comments stripped so the
# workflow comment's placeholder text never counts. Newest item is first.
appcast_newest_attr() {
    [[ -f "$1" ]] || return 0
    perl -0777 -pe 's/<!--.*?-->//gs' "$1" 2>/dev/null \
        | grep -oE "$2=\"[^\"]+\"" | head -1 | sed -E 's/.*="([^"]+)"/\1/' || true
}

# Highest sparkle:version in the checked-out appcast and in local main's copy
# (a branch's appcast can lag main's, where items are committed).
newest_appcast_build() {
    local repo_root="$1"
    {
        [[ -f "$repo_root/website/appcast.xml" ]] && cat "$repo_root/website/appcast.xml"
        if git -C "$repo_root" rev-parse --verify -q main >/dev/null 2>&1; then
            git -C "$repo_root" show main:website/appcast.xml 2>/dev/null
        fi
        true
    } | perl -0777 -pe 's/<!--.*?-->//gs' \
      | grep -oE 'sparkle:version="[0-9]+"' | grep -oE '[0-9]+' \
      | sort -rn | head -1 || true
}

# Succeeds when <newest> is empty or <candidate> is strictly greater.
build_number_is_newer() {
    local candidate="$1" newest="$2"
    [[ -z "$newest" ]] && return 0
    (( candidate > newest ))
}

# Compare dotted versions: prints 1 (a > b), 0 (equal) or -1 (a < b).
ver_cmp() {
    local -a a b
    a=(${(s:.:)1}); b=(${(s:.:)2})
    local i x y
    for (( i = 1; i <= (${#a} > ${#b} ? ${#a} : ${#b}); i++ )); do
        x=${a[i]:-0}; y=${b[i]:-0}
        (( x > y )) && { print 1; return; }
        (( x < y )) && { print -- -1; return; }
    done
    print 0
}

# Pull the signature and length out of sign_update's one line of output:
#   sparkle:edSignature="…" length="…"
sign_update_signature() { print -r -- "$1" | grep -oE 'sparkle:edSignature="[^"]+"' | sed -E 's/.*="([^"]+)"/\1/'; }
sign_update_length() { print -r -- "$1" | grep -oE 'length="[0-9]+"' | sed -E 's/.*="([0-9]+)"/\1/'; }

# The Sparkle <item> for website/appcast.xml.
# appcast_item_xml <short> <build> <minSystem> <edSignature> <length> <pubDate>
appcast_item_xml() {
    local short="$1" build="$2" min_system="$3" sig="$4" length="$5" pubdate="$6"
    cat <<ITEM
    <item>
      <title>${short}</title>
      <pubDate>${pubdate}</pubDate>
      <sparkle:minimumSystemVersion>${min_system}</sparkle:minimumSystemVersion>
      <sparkle:releaseNotesLink>$(release_notes_url "$short")</sparkle:releaseNotesLink>
      <description><![CDATA[
        TODO: paste user-visible release notes for ${short} here.
      ]]></description>
      <enclosure
        url="$(release_dmg_url "$short")"
        sparkle:version="${build}"
        sparkle:shortVersionString="${short}"
        sparkle:edSignature="${sig}"
        length="${length}"
        type="application/octet-stream" />
    </item>
ITEM
}

# Locate Sparkle's sign_update. It ships as an SPM artifact: under YardKit's
# .build after `swift package resolve`, under make-release.sh's
# build/DerivedData after a Release build, or in Xcode's DerivedData.
find_sign_update() {
    local repo_root="$1"
    local -a candidates=(
        "$repo_root/YardKit/.build/artifacts/sparkle/Sparkle/bin/sign_update"
        "$repo_root/build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update"
        $HOME/Library/Developer/Xcode/DerivedData/Switchyard-*/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update(N)
    )
    local c
    for c in $candidates; do
        [[ -x "$c" ]] && { print -r -- "$c"; return 0; }
    done
    return 1
}
