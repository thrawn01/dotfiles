function captain-next --description "Launch/resume a Linear ticket as a herdr worktree + Claude session"
    # The captain's "hands": create (or reuse) the worktree on the ticket's exact
    # Linear branch, launch Claude in it, clear the first-run trust gate, and inject
    # /linear-start or /linear-resume. Branch name is REQUIRED — the /captain skill
    # fetches it from Linear (via MCP) and passes it here, so this stays auth-free.
    #
    #   captain-next <TICKET> <BRANCH> [--label TEXT] [--start|--resume] [--base REF] [--no-focus]
    #
    # Mode is auto-detected from branch pre-existence (existing branch => resume)
    # unless --start/--resume overrides it. --label sets herdr's workspace display
    # name (keep it <= 40 chars); omit it to fall back to herdr's branch-derived name.
    argparse 'base=' 'label=' 'no-focus' 'start' 'resume' -- $argv
    or return 1

    set -l ticket $argv[1]
    set -l br $argv[2]
    if test -z "$ticket" -o -z "$br"
        echo "usage: captain-next <TICKET> <BRANCH> [--label TEXT] [--start|--resume] [--base REF] [--no-focus]" >&2
        return 2
    end

    set -l base main
    set -q _flag_base; and set base $_flag_base

    set -l repo (git rev-parse --show-toplevel 2>/dev/null)
    if test -z "$repo"
        echo "captain-next: not inside a git repository (cd to the target repo first)" >&2
        return 1
    end

    # Recover claude-branch's remote-tracking behavior: if the branch lives on the
    # remote but not locally, create a local tracking branch so herdr checks it out
    # (herdr's worktree create only inspects local branches, else builds from --base).
    git -C $repo fetch --no-tags origin $br 2>/dev/null
    set -l existed 0
    if git -C $repo show-ref --verify --quiet "refs/heads/$br"
        set existed 1
    else if git -C $repo show-ref --verify --quiet "refs/remotes/origin/$br"
        git -C $repo branch --track $br "origin/$br" 2>/dev/null
        set existed 1
    end

    set -l mode
    if set -q _flag_start
        set mode start
    else if set -q _flag_resume
        set mode resume
    else if test $existed -eq 1
        set mode resume
    else
        set mode start
    end

    # Create when no worktree exists yet, open when one does — herdr's `worktree
    # create` errors on an existing checkout; `worktree open` is idempotent
    # (already_open: true) and returns the same JSON shape.
    # Forward the display label only when given; an empty list expands to nothing,
    # so herdr keeps its branch-derived default when --label is omitted.
    set -l label_args
    set -q _flag_label; and set label_args --label $_flag_label

    set -l wt (git -C $repo worktree list --porcelain | awk -v b="refs/heads/$br" '$1=="worktree"{p=$2} $1=="branch" && $2==b {print p; exit}')
    set -l created
    if test -n "$wt"
        set created (herdr worktree open --cwd $repo --branch $br $label_args --no-focus --json 2>&1)
    else
        set created (herdr worktree create --cwd $repo --branch $br --base $base $label_args --no-focus --json 2>&1)
    end
    set -l ws (echo $created | jq -r '.result.worktree.open_workspace_id // empty' 2>/dev/null)
    set -l ck (echo $created | jq -r '.result.worktree.path // empty' 2>/dev/null)
    if test -z "$ws" -o -z "$ck"
        echo "captain-next: worktree create failed:" >&2
        echo $created >&2
        return 1
    end

    # Launch Claude — BOTH --workspace and --cwd, or it strands in the focused
    # workspace / lands in $HOME. The agent NAME (first arg) must be unique across
    # live herdr agents, so derive it from the ticket — one agent per ticket. A
    # hardcoded "claude" collides with any other running captain session
    # (agent_name_taken), which also strands an extra shell pane on the retry.
    set -l agent (string lower $ticket)
    set -l started (herdr agent start $agent --workspace $ws --cwd $ck --no-focus -- claude 2>&1)
    set -l pane (echo $started | jq -r '.result.agent.pane_id // empty' 2>/dev/null)
    if test -z "$pane"
        echo "captain-next: agent start failed (worktree $ws is created; retry the agent start)" >&2
        echo $started >&2
        return 1
    end

    # Inject /linear-start|resume, clearing the first-run "trust this folder?" gate if
    # it appears. The agent reads as idle while the boot splash is still up and readline
    # isn't accepting keys yet, so a single fire-and-forget send races the launch and the
    # keystrokes drop (the pane ends up idle at an empty prompt). Poll the visible screen,
    # send only once a prompt is drawn, then VERIFY the command text landed and re-send if
    # it didn't. Idempotent: the ticket id already on screen means a prior send stuck.
    herdr wait agent-status $pane --status idle --timeout 12000 >/dev/null 2>&1
    set -l cmd "/linear-$mode $ticket"
    set -l sent 0
    for i in (seq 20)
        set -l screen (herdr agent read $pane --source visible --lines 20 2>/dev/null | jq -r '.result.read.text // ""')
        # First-run trust gate reads as idle; accept it (empty run = enter) then re-poll.
        if string match -qi '*trust this folder*' -- $screen
            herdr pane run $pane "" >/dev/null 2>&1
            sleep 1
            continue
        end
        # Already landed (this or a prior iteration's send took).
        if string match -q "*$ticket*" -- $screen
            set sent 1
            break
        end
        # Send only once the input prompt is drawn — avoid typing into the splash.
        if string match -q '*❯*' -- $screen
            herdr pane run $pane $cmd >/dev/null 2>&1
            sleep 1
            set -l after (herdr agent read $pane --source visible --lines 20 2>/dev/null | jq -r '.result.read.text // ""')
            if string match -q "*$ticket*" -- $after
                set sent 1
                break
            end
        end
        sleep 1
    end

    if not set -q _flag_no_focus
        herdr workspace focus $ws >/dev/null 2>&1
    end

    if test $sent -eq 1
        set_color green; echo "captain-next: $ticket → /linear-$mode"; set_color normal
    else
        set_color yellow; echo "captain-next: $ticket launched, but /linear-$mode injection UNCONFIRMED"; set_color normal
        set_color brblack; printf '  inject manually: herdr pane run %s "%s"\n' $pane $cmd; set_color normal
    end
    printf '  branch:    %s\n' $br
    printf '  worktree:  %s\n' $ck
    printf '  workspace: %s   pane: %s\n' $ws $pane
    set_color brblack; printf '  attach:    herdr workspace focus %s\n' $ws; set_color normal
end
