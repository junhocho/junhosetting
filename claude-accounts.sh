# Per-account agents: jclaude / jcodex = jacey account, nclaude / ncodex = nelya account.  (bash + zsh, macOS + Linux)
# Login slot per account: ~/.claude-<acct> (macOS keychain entry / credentials). Settings, sessions and
# skills stay shared in ~/.claude; only .claude.json (so /status shows the right email) lives in
# ~/.claude-view-<acct>, built by ~/.claude/scripts/claude_account_view.py (machine-local, not in repo).
# Inside Herdr the pane gets an account token so the sidebar colors the agent (jacey mint, nelya orange).
# Sourced from ~/.zshrc / ~/.bashrc on personal machines (junhombp, mm, 4080).
unalias jclaude nclaude 2>/dev/null

_herdr_acct() {
  [ -n "$HERDR_PANE_ID" ] || return 0
  "${HERDR_BIN_PATH:-herdr}" pane report-metadata "$HERDR_PANE_ID" --source account "$@" >/dev/null 2>&1 || true
}

_claude_as() {
  local who="$1" slot="$HOME/.claude-$1" view other rc
  shift
  view=$(python3 "$HOME/.claude/scripts/claude_account_view.py" "$who") || return 1
  if [ "$(uname -s)" = Darwin ]; then
    local kc="$HOME/Library/Keychains/login.keychain-db"
    if ! security show-keychain-info "$kc" >/dev/null 2>&1; then
      echo "키체인이 잠겨 있어요. 맥 로그인 암호를 넣으면 풀립니다." >&2
      security unlock-keychain "$kc" || { echo "키체인을 못 풀어서 띄우지 않았어요." >&2; return 1; }
    fi
  fi
  # Refuse to start on a console/API login (the CLI silently falls back to it when the slot is empty).
  if ! env -u ANTHROPIC_API_KEY CLAUDE_CONFIG_DIR="$view" CLAUDE_SECURESTORAGE_CONFIG_DIR="$slot" \
       claude auth status 2>/dev/null </dev/null | grep -q '"authMethod": *"claude.ai"'; then
    echo "$(basename "$slot") 의 구독 로그인이 없어서 띄우지 않았어요. 처음 한 번 로그인:" >&2
    echo "  CLAUDE_CONFIG_DIR=$view CLAUDE_SECURESTORAGE_CONFIG_DIR=$slot claude auth login" >&2
    return 1
  fi
  [ "$who" = jacey ] && other=nelya || other=jacey
  _herdr_acct --token "$who=claude" --clear-token "$other" --clear-token acct
  # Herdr may reset pane metadata once it detects the agent, so report again shortly after start.
  ( ( sleep 4; _herdr_acct --token "$who=claude" --clear-token "$other" --clear-token acct ) >/dev/null 2>&1 & )
  env -u ANTHROPIC_API_KEY CLAUDE_CONFIG_DIR="$view" CLAUDE_SECURESTORAGE_CONFIG_DIR="$slot" \
    claude --dangerously-skip-permissions "$@"
  rc=$?
  _herdr_acct --clear-token jacey --clear-token nelya --clear-token acct
  return $rc
}
jclaude() { _claude_as jacey "$@"; }
nclaude() { _claude_as nelya "$@"; }

# Per-account Codex: jcodex = jacey, ncodex = nelya.  First login on a machine: `jcodex login`.
# The login folder differs per machine (~/.codex_<acct> or plain ~/.codex), so pick the one whose login
# email maps to the account in ~/.config/herdr/agent-accounts.json (machine-local, not in repo).
# Set CODEX_ACCOUNT_FLAG in the rc file to pass one extra option on that machine.
unalias jcodex ncodex 2>/dev/null

_codex_account_name() {
  python3 - "$1" <<'PYCODEX'
import base64, json, os, sys
try:
    with open(os.path.join(sys.argv[1], "auth.json")) as f:
        part = json.load(f)["tokens"]["id_token"].split(".")[1]
    email = json.loads(base64.urlsafe_b64decode(part + "=" * (-len(part) % 4)))["email"]
    with open(os.path.expanduser("~/.config/herdr/agent-accounts.json")) as f:
        name = json.load(f).get(email)
    if name in ("jacey", "nelya"):
        print(name)
        sys.exit(0)
except (OSError, ValueError, KeyError, IndexError, TypeError):
    pass
sys.exit(1)
PYCODEX
}

_codex_home() {
  local who="$1" dir
  for dir in "$HOME/.codex_$who" "$HOME/.codex"; do
    if [ "$(_codex_account_name "$dir")" = "$who" ]; then
      printf '%s\n' "$dir"
      return 0
    fi
  done
  return 1
}

# The native status line can display a profile name. Select an empty profile
# named for the actual login, leaving manually chosen profiles in control.
_codex_run() {
  local bin="$1" home="$2" who profile arg
  shift 2
  for arg in "$@"; do
    case "$arg" in
      -p|--profile|--profile=*|-p?*|login|logout)
        env CODEX_HOME="$home" "$bin" "$@"
        return $?
        ;;
      --) break ;;
    esac
  done
  if who=$(_codex_account_name "$home"); then
    profile="$home/$who.config.toml"
    if [ ! -e "$profile" ]; then
      (set -C; printf '%s\n' '# Account label for the Codex status line.' > "$profile") 2>/dev/null || true
    fi
    if [ -f "$profile" ]; then
      env CODEX_HOME="$home" "$bin" --profile "$who" "$@"
      return $?
    fi
  fi
  env CODEX_HOME="$home" "$bin" "$@"
}

_codex_default() {
  _codex_run codex "${CODEX_HOME:-$HOME/.codex}" --dangerously-bypass-approvals-and-sandbox "$@"
}

_codex_as() {
  local who="$1" cmd="$2" home other rc bin="$HOME/.codex/pkg/current/bin/codex"
  shift 2
  [ -x "$bin" ] || bin=codex
  if ! home=$(_codex_home "$who"); then
    home="$HOME/.codex_$who"
    if [ "$1" != login ]; then
      echo "$who 계정의 Codex 로그인이 없어서 띄우지 않았어요. 처음 한 번 로그인: $cmd login" >&2
      return 1
    fi
    mkdir -p "$home" && chmod 700 "$home"
    # New folder: share the settings of the default one.
    [ -e "$home/config.toml" ] || [ ! -f "$HOME/.codex/config.toml" ] || ln -s "$HOME/.codex/config.toml" "$home/config.toml"
  fi
  if [ "$1" = login ]; then env CODEX_HOME="$home" "$bin" "$@"; return; fi
  [ "$who" = jacey ] && other=nelya || other=jacey
  _herdr_acct --token "$who=codex" --clear-token "$other" --clear-token acct
  ( ( sleep 4; _herdr_acct --token "$who=codex" --clear-token "$other" --clear-token acct ) >/dev/null 2>&1 & )
  _codex_run "$bin" "$home" ${CODEX_ACCOUNT_FLAG:+"$CODEX_ACCOUNT_FLAG"} "$@"
  rc=$?
  _herdr_acct --clear-token jacey --clear-token nelya --clear-token acct
  return $rc
}
jcodex() { _codex_as jacey jcodex "$@"; }
ncodex() { _codex_as nelya ncodex "$@"; }
