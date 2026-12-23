#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
git_action() (
  cd "$root" || exit 1
  [ -e .git ] || { echo 'Run from a Git checkout.' >&2; exit 1; }
  branch=$(git symbolic-ref --quiet --short HEAD) || {
    echo 'Check out a branch before syncing with origin.' >&2
    exit 1
  }
  for state in MERGE_HEAD REBASE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-merge rebase-apply; do
    if [ -e "$(git rev-parse --git-path "$state")" ]; then
      echo 'Finish the pending Git operation first.' >&2
      exit 1
    fi
  done

  # Preserve local commit IDs and retry once only if origin advanced.
  for attempt in 1 2; do
    git fetch origin "refs/heads/$branch" || exit 1
    remote=$(git rev-parse FETCH_HEAD) || exit 1
    if [ "$attempt" = 2 ] && git merge-base --is-ancestor "$remote" HEAD; then
      exit 1
    fi
    git merge --ff --no-edit --autostash "$remote" || exit 1
    git diff --quiet --diff-filter=U || exit 1
    [ "$1" = git-push ] || exit 0
    git push origin "HEAD:refs/heads/$branch" && exit 0
  done
  exit 1
)

setup_menu() {
  printf '1) git pull (git-pull)\n2) git push (git-push)\n0) Cancel\nSelection: '
  local selection
  read -r selection || return 1
  case "$selection" in
    1) git_action git-pull ;;
    2) git_action git-push ;;
    0) return 0 ;;
    *) echo 'Invalid selection' >&2; return 2 ;;
  esac
}

command="${1:-}"
if [ -z "$command" ]; then
  printf '1) Setup (git pull / git push)
3) Release All
2) Release All Missing
0) Exit
Selection: '
  read -r choice
  case "$choice" in 1) command=setup;; 3) command=release-all;; 2) command=release-all-missing;; 0) exit 0;; *) echo 'Invalid selection' >&2; exit 2;; esac
else
  shift
fi
case "$command" in
  setup) setup_menu ;;
  git-pull|git-push) git_action "$command" ;;
  release-all|release-all-missing) exec bash "$root/releases/$command.sh" "$@" ;;
  *) echo "Usage: $0 [setup|git-pull|git-push|release-all|release-all-missing] [--check] [version]" >&2; exit 2 ;;
esac
