function claude-workspace --description "Open a branch as a herdr worktree workspace with Claude running in it"
    #   claude-workspace <branch> [--base REF] [--label TEXT] [--no-focus] [-- CLAUDE_ARGS...]
    #
    # Creates the worktree when the branch has none, reopens it when it does, and
    # starts Claude in the workspace's root pane unless an agent already runs there.
    argparse 'base=' 'label=' 'no-focus' -- $argv
    or return 1

    set -l br $argv[1]
    if test -z "$br"
        echo "usage: claude-workspace <branch> [--base REF] [--label TEXT] [--no-focus] [-- CLAUDE_ARGS...]" >&2
        return 2
    end
    set -l claude_args $argv[2..-1]

    set -l repo (git rev-parse --show-toplevel 2>/dev/null)
    if test -z "$repo"
        echo "claude-workspace: not inside a git repository" >&2
        return 1
    end

    set -l base main
    set -q _flag_base; and set base $_flag_base
    set -l label_args
    set -q _flag_label; and set label_args --label $_flag_label

    # herdr only checks out local branches, so a branch that exists only on the
    # remote needs a local tracking branch first or herdr builds a new one from --base.
    if not git -C $repo show-ref --verify --quiet "refs/heads/$br"
        git -C $repo fetch --no-tags origin $br 2>/dev/null
        if git -C $repo show-ref --verify --quiet "refs/remotes/origin/$br"
            git -C $repo branch --track $br "origin/$br" >/dev/null
        end
    end

    set -l wt (git -C $repo worktree list --porcelain | awk -v b="refs/heads/$br" '$1=="worktree"{p=$2} $1=="branch" && $2==b {print p; exit}')
    set -l out
    if test -n "$wt"
        set out (herdr worktree open --cwd $repo --branch $br $label_args --no-focus --json 2>&1)
    else
        set out (herdr worktree create --cwd $repo --branch $br --base $base $label_args --no-focus --json 2>&1)
    end
    set -l ws (echo $out | jq -r '.result.workspace.workspace_id // empty' 2>/dev/null)
    set -l pane (echo $out | jq -r '.result.root_pane.pane_id // empty' 2>/dev/null)
    set -l agent_status (echo $out | jq -r '.result.root_pane.agent_status // empty' 2>/dev/null)
    set -l path (echo $out | jq -r '.result.worktree.path // empty' 2>/dev/null)
    if test -z "$ws" -o -z "$pane"
        echo "claude-workspace: herdr worktree failed:" >&2
        echo $out >&2
        return 1
    end

    # herdr reports a plain shell pane as "unknown"; anything else means an agent is already there.
    if test "$agent_status" = unknown
        # Agent names must be unique across live herdr agents, and a branch has one worktree.
        set -l agent (string lower -- (string replace -a / - -- $br))
        set -l started (herdr agent start $agent --kind claude --pane $pane -- $claude_args 2>&1)
        set -l code (echo $started | jq -r '.error.code // empty' 2>/dev/null)
        # agent_not_ready means Claude is up but waiting on its trust-this-folder prompt.
        if test -n "$code" -a "$code" != agent_not_ready
            echo "claude-workspace: agent start failed (workspace $ws exists):" >&2
            echo $started >&2
            return 1
        end
    end

    if not set -q _flag_no_focus
        herdr workspace focus $ws >/dev/null 2>&1
    end

    printf 'branch:    %s\n' $br
    printf 'worktree:  %s\n' $path
    printf 'workspace: %s   pane: %s\n' $ws $pane
end
