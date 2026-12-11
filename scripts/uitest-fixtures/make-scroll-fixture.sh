#!/bin/zsh
# make-scroll-fixture.sh <path> — #0789's commit changes window scroll
# fixture. Everything is generated here; nothing is cloned.
#
# Run inside the Tart guest by scripts/run-ui-tests-vm.sh; never shared,
# never host-live.
#
#   "0789 base"          seed.txt
#   "0789 many files"    file01.txt … file40.txt (one line each) and
#                        zz-long.txt (300 lines, the last "0789 last diff
#                        line"), so the file list and the diff both scroll
#                        and zz-long.txt is last in both.
set -euo pipefail
repo="$1"
git init -q --initial-branch=scroll-main "$repo"
cd "$repo"
git config user.email uitest@example.invalid
git config user.name 'Switchyard UI Test'
git config commit.gpgsign false
print seed > seed.txt
git add seed.txt
git commit -q -m '0789 base'
for i in {01..40}; do print "file $i" > file$i.txt; done
{ for i in {1..299}; do print "long line $i"; done; print '0789 last diff line'; } > zz-long.txt
git add .
git commit -q -m '0789 many files'
