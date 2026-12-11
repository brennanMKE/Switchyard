#!/usr/bin/env zsh
# Tag the current HEAD with v<MARKETING_VERSION> (#0737, adapted from Batty's
# tag-release.sh). Reads the version from Switchyard.xcodeproj/project.pbxproj
# (every target's MARKETING_VERSION must agree) so the tag matches what shipped.
#
# Run from a clean working tree, after release.sh produced the DMG and after
# deploy-website.sh pushed the updated appcast. Prompts before pushing the tag
# to origin — pushing is Brennan's step.
#
# Usage:
#   scripts/tag-release.sh                 # tag, then ask before pushing
#   scripts/tag-release.sh --push          # tag and push without prompting
#   scripts/tag-release.sh --no-push       # tag locally only

set -euo pipefail

SCRIPT_DIR="${0:A:h}"
REPO_ROOT="${SCRIPT_DIR:h}"
cd "$REPO_ROOT"
source "$SCRIPT_DIR/release-common.sh"
PBXPROJ="$REPO_ROOT/Switchyard.xcodeproj/project.pbxproj"

push_mode="ask"
for arg in "$@"; do
    case "$arg" in
        --push) push_mode="yes" ;;
        --no-push) push_mode="no" ;;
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

VERSION="$(marketing_version "$PBXPROJ")" || {
    print -u2 "error: MARKETING_VERSION is missing from $PBXPROJ or differs between targets"
    exit 1
}

TAG="v$VERSION"

if [[ -n "$(git status --porcelain)" ]]; then
    print -u2 "error: working tree is not clean — commit or stash first"
    git status --short
    exit 1
fi

if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
    print -u2 "error: tag $TAG already exists locally"
    print -u2 "       git tag -d $TAG to remove, then re-run"
    exit 1
fi

HEAD_SHA=$(git rev-parse --short HEAD)

print "==> Tagging HEAD ($HEAD_SHA) as $TAG"
git tag -a "$TAG" -m "Switchyard $VERSION"

print "==> Created annotated tag:"
git show --no-patch --pretty=format:'%H%n  Tagger: %an <%ae>%n  Date:   %ad%n  %s%n' "$TAG"
print ""

case "$push_mode" in
    yes)
        print "==> Pushing $TAG to origin"
        git push origin "$TAG"
        ;;
    no)
        print "Tag created locally. To publish: git push origin $TAG"
        ;;
    ask)
        print ""
        if [[ -t 0 ]]; then
            printf "Push %s to origin? [y/N] " "$TAG"
            read -r reply
            case "$reply" in
                y|Y|yes)
                    git push origin "$TAG"
                    ;;
                *)
                    print "Skipped. To publish later: git push origin $TAG"
                    ;;
            esac
        else
            print "Non-interactive; not pushing. To publish: git push origin $TAG"
        fi
        ;;
esac
