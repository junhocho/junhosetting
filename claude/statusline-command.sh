#!/bin/bash
# Shared Claude Code status line (junhosetting/claude/statusline-command.sh), linked from
# ~/.claude/statusline-command.sh on personal machines. Codex mirrors the same order with its
# built-in items ([tui].status_line in ~/.codex/config.toml):
#   dir | model | account | context | (branch | changes) | 5h | 7d [cost]
# Also used by agy (Antigravity CLI: ~/.gemini/antigravity-cli/settings.json "statusLine"), whose
# payload is Claude-like plus "product":"antigravity", "email", "plan_tier" and "quota" buckets.

# Read JSON input from stdin
input=$(cat)

# Extract information from JSON
model_name=$(echo "$input" | jq -r '.model.display_name')
current_dir=$(echo "$input" | jq -r '.workspace.current_dir')

# Extract context window information
context_size=$(echo "$input" | jq -r '.context_window.context_window_size // 200000')
current_usage=$(echo "$input" | jq '.context_window.current_usage')

product=$(echo "$input" | jq -r '.product // "claude"')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')

# Calculate context percentage
if [ -n "$used_pct" ]; then
    context_percent=$(printf "%.0f" "$used_pct")
elif [ "$current_usage" != "null" ]; then
    current_tokens=$(echo "$current_usage" | jq '.input_tokens + .cache_creation_input_tokens + .cache_read_input_tokens')
    context_percent=$((current_tokens * 100 / context_size))
else
    context_percent=0
fi

# Build context progress bar (15 chars wide)
bar_width=15
filled=$((context_percent * bar_width / 100))
empty=$((bar_width - filled))
bar=""
for ((i=0; i<filled; i++)); do bar+="█"; done
for ((i=0; i<empty; i++)); do bar+="░"; done

# Extract cost information
session_cost=$(echo "$input" | jq -r '.cost.total_cost_usd // empty')
[ -n "$session_cost" ] && session_cost=$(printf "%.4f" "$session_cost") || session_cost=""

# Get directory name (basename)
dir_name=$(basename "$current_dir")

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[0;33m'
CYAN='\033[0;36m'
MINT='\033[1;38;5;79m'     # company account (same mint as the Herdr sidebar)
ORANGE='\033[1;38;5;208m'  # personal account (same orange as the Herdr sidebar)
GRAY='\033[0;90m'
NC='\033[0m'

# Change to the current directory to get git info
cd "$current_dir" 2>/dev/null || cd /

# 상태 줄은 백그라운드 조회 — git status 가 index.lock 을 잡아 index 를 새로 쓰지 않게(10/1 헬스: 과부하 중 볼트 커밋이
# 잠금에 줄줄이 막히고 쥔 프로세스 없는 index.lock 이 남음 — git 문서 GIT_OPTIONAL_LOCKS 「background processes」 권장).
export GIT_OPTIONAL_LOCKS=0
# Get git branch
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    branch=$(git branch --show-current 2>/dev/null || echo "detached")

    status_output=$(git status --porcelain 2>/dev/null)

    if [ -n "$status_output" ]; then
        total_files=$(echo "$status_output" | wc -l | xargs)
        line_stats=$(git diff --numstat HEAD 2>/dev/null | awk '{added+=$1; removed+=$2} END {print added+0, removed+0}')

        added=$(echo $line_stats | cut -d' ' -f1)
        removed=$(echo $line_stats | cut -d' ' -f2)

        git_info=" ${YELLOW}(${branch}${NC} ${YELLOW}|${NC} ${GRAY}${total_files} files${NC}"

        [ "$added" -gt 0 ] && git_info="${git_info} ${GREEN}+${added}${NC}"
        [ "$removed" -gt 0 ] && git_info="${git_info} ${RED}-${removed}${NC}"

        git_info="${git_info}${YELLOW})${NC}"
    else
        git_info=" ${YELLOW}(${branch})${NC}"
    fi
else
    git_info=""
fi

# Add session cost if available
cost_info=""
if [ -n "$session_cost" ] && [ "$session_cost" != "null" ]; then
    cost_info=" ${GRAY}[\$${session_cost}]${NC}"
fi

# Build context bar display
context_info="${GRAY}${bar}${NC} ${context_percent}%"

# Extract rate limit information (only present for Claude.ai subscribers after first API response)
five_hour_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
five_hour_reset=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
seven_day_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')
if [ "$product" = antigravity ]; then
    # agy reports remaining fractions per quota bucket; show used % like Claude.
    five_hour_pct=$(echo "$input" | jq -r '.quota["gemini-5h"].remaining_fraction // empty | (1 - .) * 100')
    five_hour_reset=$(echo "$input" | jq -r '.quota["gemini-5h"].reset_time // empty | sub("\\.[0-9]+";"") | fromdateiso8601')
    seven_day_pct=$(echo "$input" | jq -r '.quota["gemini-weekly"].remaining_fraction // empty | (1 - .) * 100')
fi

rate_info=""
if [ -n "$five_hour_pct" ]; then
    pct_display=$(printf "%.0f" "$five_hour_pct")
    rate_info=" ${GRAY}|${NC} ${YELLOW}5h: ${pct_display}%${NC}"
    if [ -n "$five_hour_reset" ]; then
        reset_time=$(date -r "$five_hour_reset" "+%H:%M" 2>/dev/null || date -d "@$five_hour_reset" "+%H:%M" 2>/dev/null)
        [ -n "$reset_time" ] && rate_info="${rate_info} ${GRAY}reset ${reset_time}${NC}"
    fi
fi
if [ -n "$seven_day_pct" ]; then
    seven_day_display=$(printf "%.0f" "$seven_day_pct")
    rate_info="${rate_info} ${GRAY}|${NC} ${YELLOW}7d: ${seven_day_display}%${NC}"
fi

# 로그인 계정 — Claude Code 가 /login 때 ~/.claude.json 의 oauthAccount 에 적는 값(CLAUDE_CONFIG_DIR 지정 시 그 폴더).
# ANTHROPIC_API_KEY 가 있으면 구독이 아니라 Console API 키로 과금되니 그걸 먼저 보인다.
cfg_json="${CLAUDE_CONFIG_DIR:+$CLAUDE_CONFIG_DIR/.claude.json}"
cfg_json="${cfg_json:-$HOME/.claude.json}"
account_info=""
payload_email=$(echo "$input" | jq -r '.email // empty')
if [ -n "$payload_email" ]; then
    # agy (and anything else that reports its login directly)
    acct="$payload_email	$(echo "$input" | jq -r '.plan_tier // empty')"
fi
if [ -z "$payload_email" ] && [ -n "$ANTHROPIC_API_KEY" ]; then
    account_info=" ${GRAY}|${NC} ${RED}API key${NC}"
elif [ -n "$payload_email" ] || [ -f "$cfg_json" ]; then
    [ -n "$payload_email" ] || acct=$(jq -r '.oauthAccount | select(. != null) | "\(.emailAddress // "?")\t\(.planDisplayName // "")"' "$cfg_json" 2>/dev/null)
    acct_email=$(printf '%s' "$acct" | cut -f1)
    acct_plan=$(printf '%s' "$acct" | cut -f2)
    if [ -n "$acct_email" ]; then
        # Account colors follow ~/.config/herdr/agent-accounts.json (email -> jacey|nelya, machine-local).
        acct_name=$(jq -r --arg e "$acct_email" '.[$e] // empty' "$HOME/.config/herdr/agent-accounts.json" 2>/dev/null)
        case "$acct_name" in
            jacey) acct_color="$MINT" ;;
            nelya) acct_color="$ORANGE" ;;
            *) acct_color="$CYAN" ;;
        esac
        account_info=" ${GRAY}|${NC} ${acct_color}${acct_email}${NC}${acct_plan:+ ${GRAY}${acct_plan}${NC}}"
    else
        account_info=" ${GRAY}|${NC} ${RED}no login${NC}"
    fi
fi

# Output the status line
echo -e "${BLUE}${dir_name}${NC} ${GRAY}|${NC} ${CYAN}${model_name}${NC}${account_info} ${GRAY}|${NC} ${context_info}${git_info:+ ${GRAY}|${NC}}${git_info}${rate_info}${cost_info}"
