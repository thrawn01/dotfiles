function claude-branch --description "Create a git worktree with the given branch name and open Claude in it"
    if test (count $argv) -eq 0
        echo "Usage: claude-branch <branch-name>"
        return 1
    end

    set branch $argv[1]
    set git_root (git rev-parse --show-toplevel 2>/dev/null)
    if test $status -ne 0
        echo "Error: not inside a git repository"
        return 1
    end

    # Sanitize slashes so 'thrawn01/eng-86-foo' becomes a single dir, matching
    # this repo's worktree convention (.claude/worktrees/thrawn01+eng-79-...).
    set safe (string replace -a / + -- $branch)
    set worktree_path "$HOME/worktrees/$safe"

    set existing_worktree (git worktree list --porcelain | awk -v b="refs/heads/$branch" '/^worktree /{wt=$2} $0 == "branch " b {print wt}')

    if test -n "$existing_worktree"
        echo "Worktree already exists at $existing_worktree, opening Claude..."
        set worktree_path $existing_worktree
    else if test -d "$worktree_path"
        echo "Stale worktree directory found at $worktree_path (not registered with git)"
        ls "$worktree_path"
        read -P "Remove stale directory and recreate worktree? [y/N] " confirm
        if not string match -qi y -- $confirm
            return 1
        end
        command rm -rf -- "$worktree_path"
        git worktree prune
        git worktree add "$worktree_path" $branch; or return 1
    else if git show-ref --verify --quiet "refs/heads/$branch"
        git worktree add "$worktree_path" $branch; or return 1
    else
        git fetch --no-tags origin $branch 2>/dev/null
        if git show-ref --verify --quiet "refs/remotes/origin/$branch"
            echo "Found remote branch origin/$branch, creating tracking worktree..."
            git worktree add --track -b $branch "$worktree_path" "origin/$branch"; or return 1
        else
            git worktree add "$worktree_path" -b $branch; or return 1
        end
    end

    pushd "$worktree_path"
    claude

    git status

    read -P "Remove worktree '$branch'? [y/N] " answer
    popd  # always return to where you started, before any removal
    if string match -qi y -- $answer
        git worktree remove --force "$worktree_path"
    end
end
