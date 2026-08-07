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

    # Locate an existing worktree two ways: by the branch we want (wherever it
    # lives) and by the directory path we'd create (which may be checked out on
    # a different branch). A branch match wins; a path registered on another
    # branch trips a guard instead of a bogus "stale" warning.
    set branch_worktree (git worktree list --porcelain | awk -v b="refs/heads/$branch" '/^worktree /{wt=$2} $0 == "branch " b {print wt; exit}')
    set path_registered (git worktree list --porcelain | awk -v wt="$worktree_path" '$1 == "worktree" && $2 == wt {print "yes"; exit}')
    set path_branch (git worktree list --porcelain | awk -v wt="$worktree_path" '
        $1 == "worktree" {hit = ($2 == wt)}
        hit && $1 == "branch" {sub(/^branch refs\/heads\//, ""); print; exit}
        hit && $1 == "detached" {print "(detached HEAD)"; exit}')

    if test -n "$branch_worktree"
        echo "Worktree for '$branch' already exists at $branch_worktree, opening Claude..."
        set worktree_path $branch_worktree
    else if test -n "$path_registered"
        echo "Warning: $worktree_path is a registered worktree on branch '$path_branch', not '$branch'."
        read -P "Open it anyway? [y/N] " confirm
        if not string match -qi y -- $confirm
            return 1
        end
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
