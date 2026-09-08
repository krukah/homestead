#!/usr/bin/env bash
# Open a gh-dash PR in your editor, worktree-aware.
#
# Args: <repo_path> <branch> <pr_number>   (from gh-dash template vars)
#
# Editor: $GH_DASH_EDITOR, else $EDITOR, else `code`. Set it to the CLI
# command of your editor, e.g. `code`, `cursor`, `zed`, `idea`, `nvim`.
#
# Behaviour:
#   - If the branch is already checked out anywhere (main clone or an existing
#     worktree, e.g. one Claude left behind), open THAT path.
#   - Otherwise create a disposable worktree for the PR and open that.
# This sidesteps git's "branch already checked out in a worktree" error that
# plain `git checkout` (gh-dash's built-in `c`) hits.

set -euo pipefail

repo_path="${1:-}"
branch="${2:-}"
pr="${3:-}"

if [ -z "$repo_path" ] || [ "$repo_path" = "<no value>" ]; then
    echo "gh-dash: no local path for this repo. Add it to repoPaths in ~/.config/gh-dash/config.yml." >&2
    exit 1
fi

cd "$repo_path"
git worktree prune

# Fetch the branch (best effort; branch may be a fork ref we can't reach).
git fetch --quiet origin "$branch" 2>/dev/null || git fetch --quiet origin || true

# Is the branch already checked out in the main clone or any worktree?
open_path="$(git worktree list --porcelain | awk -v b="refs/heads/$branch" '
    /^worktree /{ p = substr($0, 10) }
    /^branch /{ if (substr($0, 8) == b) { print p; exit } }
')"

if [ -z "$open_path" ]; then
    wt_base="${GH_DASH_WORKTREE_DIR:-$HOME/.gh-dash-worktrees}"
    mkdir -p "$wt_base"
    open_path="$wt_base/$(basename "$repo_path")-pr${pr:-$branch}"
    if [ ! -e "$open_path" ]; then
        if git show-ref --verify --quiet "refs/heads/$branch"; then
            git worktree add "$open_path" "$branch"
        else
            git worktree add --track -b "$branch" "$open_path" "origin/$branch"
        fi
    fi
fi

editor="${GH_DASH_EDITOR:-${EDITOR:-code}}"
$editor "$open_path"
echo "Opened $open_path with $editor"
