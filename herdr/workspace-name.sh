#!/bin/sh
# Prints the focused Herdr workspace name (tab bar status entry, tmux #S equivalent).
# Runs on whichever machine hosts the Herdr server, so keep it portable (macOS + Linux).
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/.cargo/bin"
out=$(herdr workspace list 2>/dev/null) || exit 1
if command -v jq >/dev/null 2>&1; then
  printf '%s\n' "$out" | jq -r '.result.workspaces[] | select(.focused) | .label'
else
  printf '%s\n' "$out" | python3 -c 'import json,sys; print(next((w["label"] for w in json.load(sys.stdin)["result"]["workspaces"] if w.get("focused")), ""))'
fi
