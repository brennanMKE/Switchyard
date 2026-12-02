#!/bin/zsh
# make-tour-fixture.sh <clone> <dir> — the screenshot tour's repository
# (#0638, guide §11 decision 50).
#
# Run inside the Tart guest by scripts/run-ui-tests-vm.sh, only when the run
# exported a tour repository (scripts/screenshot-tour-vm.sh). <clone> is a
# `git clone --no-local --no-checkout` of a real repository (Batty by
# default) on the read-only export; <dir> becomes a writable copy with a
# working tree. Nothing host-live is touched, and there is no network.
#
# The guest has no git-lfs, and Batty stores images in LFS, so every filter
# is switched off in .git/info/attributes (`* -filter`) before the checkout:
# LFS files check out as their pointer text, which is all a screenshot needs.
#
# On top of the clone's HEAD branch, oldest first, all authored by
# "Switchyard UI Test" (UITestSupport's `historyRows` matches that by-line)
# and dated in the last ten minutes, so every tip passes the map's two-week
# recency filter:
#
#   tour-conflict   (branch off HEAD)  TOUR.md = "conflict side"
#                   subject "tour: conflicting TOUR.md"
#   <HEAD branch>   "tour: add TOUR.md"         TOUR.md = draft one
#                   "tour: tighten TOUR.md"     TOUR.md = draft two  (the tip
#                   the tour folds into its parent and undoes)
#
# Merging tour-conflict into the HEAD branch is an add/add conflict on TOUR.md.
# Then a stash ("tour stash": README.md edited), AGENTS.md edited and STAGED,
# CLAUDE.md edited and NOT staged — the Commit view's two lists.
set -euo pipefail
src="$1"
dir="$2"
export GIT_CONFIG_NOSYSTEM=1

rm -rf "$dir"
mkdir -p "${dir:h}"
cp -R "$src" "$dir"
cd "$dir"
mkdir -p .git/info
print -r -- '* -filter' >> .git/info/attributes
git config user.email uitest@example.invalid
git config user.name 'Switchyard UI Test'
git config commit.gpgsign false
git reset -q --hard HEAD

base=$(( $(date +%s) - 600 ))
n=0
commit() { # <message arguments...>
  n=$(( n + 1 ))
  local stamp="@$(( base + n * 60 )) +0000"
  GIT_AUTHOR_DATE="$stamp" GIT_COMMITTER_DATE="$stamp" git commit -q "$@"
}

branch=$(git symbolic-ref --short HEAD)
git switch -q -c tour-conflict
printf 'conflict side\n' > TOUR.md
git add TOUR.md
commit -m 'tour: conflicting TOUR.md'

git switch -q "$branch"
printf '# Tour\n\nDraft one.\n' > TOUR.md
git add TOUR.md
commit -m 'tour: add TOUR.md'
printf '# Tour\n\nDraft two, tightened.\n' > TOUR.md
git add TOUR.md
commit -m 'tour: tighten TOUR.md'

printf '\nTour stash line.\n' >> README.md
git stash push -q -m 'tour stash' -- README.md

printf '\nTour staged line.\n' >> AGENTS.md
git add AGENTS.md
printf '\nTour unstaged line.\n' >> CLAUDE.md
