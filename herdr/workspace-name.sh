#!/bin/sh
# Prints the focused Herdr workspace name (tab bar status entry, tmux #S equivalent).
# Runs on whichever machine hosts the Herdr server, so keep it portable (macOS + Linux).
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/.cargo/bin"
# Piggyback (this runs every second on the viewed machine's server): refresh the per-account
# agent colors at most every 5s, in the background, so newly started claude/codex get colored.
stamp="${TMPDIR:-/tmp}/herdr-acct-tag.$(id -u)"; now=$(date +%s); last=$(cat "$stamp" 2>/dev/null || echo 0)
if [ $((now - last)) -ge 5 ]; then
  echo "$now" > "$stamp"
  (python3 "$(dirname "$0")/plugins/machine-tag/agent_account.py" >/dev/null 2>&1 &)
fi
out=$(herdr workspace list 2>/dev/null) || exit 1
if command -v jq >/dev/null 2>&1; then
  printf '%s\n' "$out" | jq -r '.result.workspaces[] | select(.focused) | .label'
else
  printf '%s\n' "$out" | python3 -c 'import json,sys; print(next((w["label"] for w in json.load(sys.stdin)["result"]["workspaces"] if w.get("focused")), ""))'
fi
