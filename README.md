## dotfiles

**Installation**

```console
$ python setup.py
```

To install the scripts in /usr/local/bin

```console
$ python setup.py /usr/local/bin
```

## Fish prompt (Tide)

The fish prompt is [Tide](https://github.com/IlanCosman/tide). All of its
configuration lives in fish *universal variables*, which are not committed
directly. Instead the repo tracks a snapshot so the prompt can be restored
exactly without re-running the `tide configure` wizard:

- `fish_plugins` — fisher manifest (fisher, tide@v6, nvm.fish)
- `tide_prompt.fish` — snapshot of every `tide_*` setting (colors, icons, layout)
- `functions/claude-branch.fish` — worktree + Claude helper

Tide's own prompt functions (`fish_prompt`, `fish_mode_prompt`) are installed
by fisher with the plugin and read these variables at runtime, so they are not
tracked here.

### Restore the prompt on a fresh machine

```fish
# After cloning this repo and installing fish:
# 1. Install fisher
curl -sL https://git.io/fisher | source && fisher install jorgebucaran/fisher
# 2. Reinstall plugins from the tracked manifest (this provides Tide's prompt)
cp fish_plugins ~/.config/fish/ ; and fisher update
# 3. Drop in config + helper functions
cp config.fish ~/.config/fish/
cp functions/claude-branch.fish ~/.config/fish/functions/
# 4. Restore every Tide setting, then rebuild the prompt from them
source tide_prompt.fish ; and tide reload
```

### Updating the snapshot

After changing the prompt with `tide configure`, refresh the snapshot:

```console
$ bin/dump-tide-config
```

Then commit the updated `tide_prompt.fish`.

