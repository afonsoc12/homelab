#!/usr/bin/env bash
# review-diff: show every change on a branch as one reviewable diff in code-server, without opening a PR.
#
#   review-diff [branch] [base]   print the link for <branch> (default: the current branch) against <base>
#                                 (default: origin/<default branch>)
#   review-diff --clean           remove all review copies
#
# It makes a throwaway checkout of the branch under ~/work/.review whose HEAD sits at the merge base, so the
# branch's changes appear under "Staged Changes" in the Source Control view (click a file for its diff, or open
# all changes at once). Nothing is pushed and your branch is untouched.
set -euo pipefail

review_root="$HOME/work/.review"

if [ "${1:-}" = "--clean" ]; then
  if [ -d "$review_root" ]; then
    for dir in "$review_root"/*; do
      [ -e "$dir" ] || continue
      git -C "$dir" worktree remove --force "$dir" 2>/dev/null || true
    done
  fi
  echo "review copies removed"
  exit 0
fi

: "${CODE_SERVER_URL:?CODE_SERVER_URL is not set (this only works inside a Coder workspace)}"
repo=$(git rev-parse --show-toplevel)
name=$(basename "$repo")
branch=${1:-$(git rev-parse --abbrev-ref HEAD)}
default=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##' || true)
base=${2:-origin/${default:-master}}

tip=$(git rev-parse --verify "$branch^{commit}")
merge_base=$(git merge-base "$base" "$tip")
dir="$review_root/$name-$(printf '%s' "$branch" | tr '/' '-')"

if [ -e "$dir" ]; then
  git worktree remove --force "$dir"
fi
mkdir -p "$review_root"
git worktree add -q --detach "$dir" "$tip"
git -C "$dir" reset -q --soft "$merge_base"

files=$(git -C "$dir" diff --cached --numstat | wc -l | tr -d ' ')
commits=$(git rev-list --count "$merge_base..$tip")
echo "$branch: $files files changed in $commits commits, against $(git rev-parse --short "$merge_base")"
echo "Open this (Source Control, Staged Changes holds the diff):"
echo "${CODE_SERVER_URL}?folder=$dir"
