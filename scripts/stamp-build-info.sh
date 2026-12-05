#!/bin/zsh
# stamp-build-info.sh <path/to/built/Info.plist> <source-root> <configuration>
# — write which build this is into the BUILT app's Info.plist (#0700).
#
# Called by the Switchyard target's "Stamp build info" Run Script phase with
# "$TARGET_BUILD_DIR/$INFOPLIST_PATH" "$SRCROOT" "$CONFIGURATION". Never pass it
# the source Switchyard/Info.plist: that file is checked in.
#
# Keys written (all strings except SYGitDirty):
#   SYGitCommit          `git rev-parse --short HEAD`, or "unknown" outside git
#   SYGitDirty           true when tracked files differ from HEAD (staged or
#                        not). Untracked files do not count.
#   SYBuildDate          UTC, ISO-8601, e.g. 2026-12-05T04:12:33Z
#   SYBuildConfiguration Debug / Release
# YardUI's BuildInfo reads them for the About panel.
#
# It never fails the build: a `git archive` export (the VM UI runner) has no
# repository, and stamps "unknown".
set -u
plist="$1"
srcroot="$2"
configuration="${3:-unknown}"
buddy=/usr/libexec/PlistBuddy

if [[ ! -f "$plist" ]]; then
  # PlistBuddy would create a new file here; a missing plist is a build-layout
  # surprise to report, not something to invent.
  print -u2 "warning: stamp-build-info: no Info.plist at $plist; nothing stamped"
  exit 0
fi

commit=unknown
dirty=false
if sha="$(git -C "$srcroot" rev-parse --short HEAD 2>/dev/null)" && [[ -n "$sha" ]]; then
  commit="$sha"
  if [[ -n "$(git -C "$srcroot" status --porcelain --untracked-files=no 2>/dev/null)" ]]; then
    dirty=true
  fi
fi
date="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

# Delete-then-Add: Add fails on an existing key and Set fails on a missing one.
stamp() {  # key type value
  "$buddy" -c "Delete :$1" "$plist" >/dev/null 2>&1
  "$buddy" -c "Add :$1 $2 $3" "$plist" \
    || print -u2 "warning: stamp-build-info: could not write $1 to $plist"
}
stamp SYGitCommit string "$commit"
stamp SYGitDirty bool "$dirty"
stamp SYBuildDate string "$date"
stamp SYBuildConfiguration string "$configuration"
print "note: stamped $commit$([[ $dirty == true ]] && print -n -- -dirty) $configuration $date into $plist"
exit 0
