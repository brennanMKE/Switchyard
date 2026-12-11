#!/usr/bin/env zsh
# Push the website/ tree to photon:/var/www/vhosts/switchyard.sstools.co/,
# which serves https://switchyard.sstools.co/ (target set in
# scripts/website-target.sh). #0737, adapted from Batty's deploy-website.sh.
# Brennan-run, or run with his go-ahead each time. Run -n first and read the
# list.
#
# Usage: deploy-website.sh [-n|--dry-run] [--dest <rsync-destination>] [-h]
#   -n, --dry-run   rsync -n: list what would be sent, change nothing
#   --dest DEST     rsync destination instead of the photon target
#                   (host:path, or a local directory)
#
# Every README.md is never sent. When website/.deploy-hold exists (rsync
# --exclude-from format, one anchored path per line, as Batty's), the paths
# in it are not sent either, nor the file itself. No env vars: ssh options
# come from ~/.ssh/config.
#
# No rsync --delete: the server holds files that exist only there (older
# DMGs), so a file removed from website/ must be removed on the server by
# hand. Excludes .DS_Store and editor cruft.
#
# Run after the release pipeline completes and after appcast.xml has the new
# <item>. Does NOT bump versions, sign, notarize, or tag — those are separate
# scripts (scripts/RELEASE.md).

set -euo pipefail

SCRIPT_DIR="${0:A:h}"
REPO_ROOT="${SCRIPT_DIR:h}"
SITE_DIR="$REPO_ROOT/website"
source "$SCRIPT_DIR/website-target.sh"

DRY_RUN=0
DEST="$SWITCHYARD_WEBSITE_HOST:$SWITCHYARD_WEBSITE_PATH/"

usage() {
    print -u2 "usage: deploy-website.sh [-n|--dry-run] [--dest <rsync-destination>] [-h]"
}

while (( $# )); do
    case "$1" in
        -n|--dry-run) DRY_RUN=1 ;;
        --dest)
            if (( $# < 2 )) || [[ -z "$2" ]]; then
                usage; exit 2
            fi
            DEST="$2"; shift ;;
        -h|--help)
            sed -n '2,/^set -euo/p' "$0" | sed '/^set -euo/d' | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *) print -u2 "deploy-website: unknown argument $1"; usage; exit 2 ;;
    esac
    shift
done

# --- Preflight ---------------------------------------------------------------

if [[ ! -d "$SITE_DIR" ]]; then
    print -u2 "error: $SITE_DIR does not exist; nothing to deploy"
    exit 1
fi

if [[ ! -f "$SITE_DIR/index.html" ]]; then
    print -u2 "error: $SITE_DIR/index.html missing — bail before pushing a broken site"
    exit 1
fi

if [[ ! -f "$SITE_DIR/appcast.xml" ]]; then
    print -u2 "warning: $SITE_DIR/appcast.xml is missing — Sparkle clients will 404 on update checks"
elif ! xmllint --noout "$SITE_DIR/appcast.xml"; then
    print -u2 "error: $SITE_DIR/appcast.xml is not well-formed XML; nothing deployed"
    exit 1
fi

hold_flags=()
if [[ -f "$SITE_DIR/.deploy-hold" ]]; then
    hold_flags=(--exclude-from="$SITE_DIR/.deploy-hold" --exclude=.deploy-hold)
fi

# --- Deploy ------------------------------------------------------------------

print "==> Deploying website to $DEST"
print "    Source: $SITE_DIR/"
(( DRY_RUN )) && print "    DRY RUN (rsync -n): nothing is changed"

# rsync creates files but not the leaf directory; fail loudly on a mistyped path.
if [[ "$DEST" == *:* ]]; then
    dest_host="${DEST%%:*}"
    dest_path="${DEST#*:}"
    if ! ssh "$dest_host" "test -d \"$dest_path\""; then
        print -u2 "error: remote directory $dest_path does not exist on $dest_host"
        print -u2 "       ssh in and create it (the vhost is set up on photon), then re-run"
        exit 1
    fi
elif [[ ! -d "$DEST" ]]; then
    print -u2 "error: directory $DEST does not exist"
    exit 1
fi

dry_flag=()
(( DRY_RUN )) && dry_flag=(-n)

rsync -avz "${dry_flag[@]}" \
    "${hold_flags[@]}" --exclude=README.md \
    --exclude '.DS_Store' --exclude '.gitkeep' --exclude '*.swp' --exclude '*.bak' \
    "$SITE_DIR/" "$DEST"

if (( DRY_RUN )); then
    print "==> Dry run only. Read the list: no README.md, nothing held."
else
    print "==> Done. Verify https://switchyard.sstools.co/ and"
    print "    curl -sI https://switchyard.sstools.co/appcast.xml"
    print "    curl -sI https://switchyard.sstools.co/downloads/Switchyard-<X.Y.Z>.dmg"
fi
