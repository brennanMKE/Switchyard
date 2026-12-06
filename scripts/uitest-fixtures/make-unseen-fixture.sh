#!/bin/zsh
# make-unseen-fixture.sh <dir> — #0730's fixture: four small repositories
# under <dir>, each `git init` plus two scripted commits (no clone):
#
#   <dir>/shown   the repository a spike opens a window on
#   <dir>/agent-a  repositories no window shows until the CLI changes them
#   <dir>/agent-b
#   <dir>/agent-c
#
# Run inside the Tart guest by scripts/run-ui-tests-vm.sh; never host-live.
set -euo pipefail
dir="$1"
mkdir -p "$dir"
for name in shown agent-a agent-b agent-c; do
  repo="$dir/$name"
  git init -q --initial-branch=main "$repo"
  git -C "$repo" config user.email uitest@example.invalid
  git -C "$repo" config user.name 'Switchyard UI Test'
  git -C "$repo" config commit.gpgsign false
  printf 'one\n' > "$repo/one.txt"
  git -C "$repo" add one.txt
  git -C "$repo" commit -q -m "0730 $name first commit"
  printf 'two\n' > "$repo/two.txt"
  git -C "$repo" add two.txt
  git -C "$repo" commit -q -m "0730 $name second commit"
done
