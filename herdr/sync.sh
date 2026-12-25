#!/bin/sh
# Pull the shared Herdr config from ~/junhosetting and reload this machine's Herdr server.
# Bound to prefix+shift+u in config.toml (runs on the machine you are looking at).
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/.cargo/bin"
echo "== $(hostname)"
git -C "$HOME/junhosetting" pull --ff-only && herdr server reload-config
