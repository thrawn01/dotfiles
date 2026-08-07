#!/usr/bin/env python3

"""Install fish shell functions, config, plugins, and herdr config."""

import os
import sys
from os import path


def symlink(src, dst):
    if path.exists(dst) or path.islink(dst):
        os.remove(dst)
    os.symlink(src, dst)
    print(f"  ln -s {src} {dst}")


def main():
    cwd = os.getcwd()
    home = os.environ.get("HOME", "")
    if not home:
        print("error: $HOME not set")
        sys.exit(1)

    fish_dir = path.join(home, ".config", "fish")
    fish_func_dir = path.join(fish_dir, "functions")
    os.makedirs(fish_func_dir, exist_ok=True)

    # Fish functions
    func_dir = path.join(cwd, "functions")
    if path.isdir(func_dir):
        for f in sorted(os.listdir(func_dir)):
            if f.endswith(".fish"):
                symlink(path.join(func_dir, f), path.join(fish_func_dir, f))

    # Fish config
    for name in ("config.fish", "fish_plugins"):
        src = path.join(cwd, name)
        if path.isfile(src):
            symlink(src, path.join(fish_dir, name))

    # Herdr config
    herdr_dir = path.join(home, ".config", "herdr")
    src = path.join(cwd, "herdr-conf.toml")
    if path.isfile(src):
        os.makedirs(herdr_dir, exist_ok=True)
        symlink(src, path.join(herdr_dir, "config.toml"))

    print("\nDone. Run 'fisher update' to install fish plugins.")


if __name__ == "__main__":
    main()
