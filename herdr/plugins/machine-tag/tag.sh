#!/bin/sh
# Report a display-only token on every pane of this Herdr server so the sidebar can color
# agents by machine: $mine (personal machines, orange) or $rlwrld (company machines, mint).
# Override per machine with ~/.config/herdr/machine-tag containing "<mine|rlwrld> <label>".
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin"
H="${HERDR_BIN_PATH:-herdr}"

if [ -f "$HOME/.config/herdr/machine-tag" ]; then
  read -r kind label < "$HOME/.config/herdr/machine-tag"
else
  host=$(hostname -s 2>/dev/null || hostname)
  case "$host" in
    *[Dd]ragon*) kind=rlwrld; label=dragon ;;
    rlwrld*) kind=rlwrld; label=rlwrld6 ;;
    junho) kind=mine; label=4080 ;;   # 4080 PC WSL
    *[Mm]acmini*|*[Mm]ac-mini*) kind=mine; label=mm ;;
    [Jj]acey*) kind=rlwrld; label=jaceymbp ;;   # company MacBook
    *[Mm]ac[Bb]ook*) kind=mine; label=junhombp ;;
    *) kind=mine; label=$host ;;
  esac
fi
[ "$kind" = rlwrld ] && other=mine || other=rlwrld

"$H" pane list 2>/dev/null \
  | tr ',' '\n' | sed -n 's/^.*"pane_id":"\([^"]*\)".*$/\1/p' \
  | while read -r pane; do
      "$H" pane report-metadata "$pane" --source machine-tag \
        --token "$kind=$label" --clear-token "$other" >/dev/null 2>&1 || true
    done

# Workspace rows in the machines tree: a colored bar before each workspace name.
"$H" workspace list 2>/dev/null \
  | tr ',' '\n' | sed -n 's/^.*"workspace_id":"\([^"]*\)".*$/\1/p' \
  | while read -r ws; do
      "$H" workspace report-metadata "$ws" --source machine-tag \
        --token "$kind=▌" --clear-token "$other" >/dev/null 2>&1 || true
    done
python3 "$(dirname "$0")/agent_account.py" 2>/dev/null || true
