#!/usr/bin/env bash
# Claude Code statusLine script (bash / Linux & macOS)
# Shows: context window usage, tracked repos + branch/dirty/ahead-behind, 5h & weekly rate limits.
# Requires: jq, git
#
# Configure via settings.json:
#   "statusLine": { "type": "command", "command": "~/path/to/statusline.sh" }

set -euo pipefail

# --- Edit this list with the repos you want tracked ---
REPOS=(
    "/path/to/repo-one"
    "/path/to/repo-two"
    "/path/to/repo-three"
)

COMPACT_WARNING_THRESHOLD=70

# --- ANSI colors ---
ESC=$'\033'
RED="${ESC}[31m"
YELLOW="${ESC}[33m"
GREEN="${ESC}[32m"
RESET="${ESC}[0m"
BLINK="${ESC}[5m"

color_for_pct() {
    local p=$1
    if [ "$p" -ge 80 ]; then echo "$RED"
    elif [ "$p" -ge 50 ]; then echo "$YELLOW"
    else echo "$GREEN"
    fi
}

data=$(cat)

# --- Context window usage ---
used=$(echo "$data" | jq -r '.context_window.total_input_tokens // 0')
limit=$(echo "$data" | jq -r '.context_window.context_window_size // 200000')
pct=$(echo "$data" | jq -r '.context_window.used_percentage // 0' | cut -d. -f1)
model=$(echo "$data" | jq -r '.model.display_name // "Claude"')

ctx_color=$(color_for_pct "$pct")

if [ "$pct" -ge "$COMPACT_WARNING_THRESHOLD" ]; then
    # Native terminal blink attribute. Support varies by terminal;
    # some ignore it and just render the text in solid red instead.
    bar="${BLINK}${RED}COMPACT RECOMMENDED!${RESET}"
else
    filled=$((pct / 10))
    empty=$((10 - filled))
    bar=$(printf '#%.0s' $(seq 1 "$filled") 2>/dev/null || true)
    bar+=$(printf -- '-%.0s' $(seq 1 "$empty") 2>/dev/null || true)
fi

# --- Per-repo branch, dirty flag, ahead/behind ---
get_repo_label() {
    local repo_path="$1"
    [ -d "$repo_path" ] || return 0

    local branch
    branch=$(git -C "$repo_path" branch --show-current 2>/dev/null || true)
    [ -z "$branch" ] && return 0

    local repo_name
    repo_name=$(basename "$repo_path")

    # Ahead/behind vs upstream. Uses the last local fetch, does NOT fetch over the network.
    local ahead_behind_label=""
    local raw
    raw=$(git -C "$repo_path" rev-list --left-right --count '@{u}...HEAD' 2>/dev/null || true)
    if [ -n "$raw" ]; then
        local behind ahead
        behind=$(echo "$raw" | awk '{print $1}')
        ahead=$(echo "$raw" | awk '{print $2}')
        local pieces=""
        [ "${ahead:-0}" -gt 0 ] && pieces="^${ahead}"
        [ "${behind:-0}" -gt 0 ] && pieces="${pieces:+$pieces }v${behind}"
        [ -n "$pieces" ] && ahead_behind_label=" ${pieces}"
    fi

    # Dirty working tree flag
    local dirty_label=""
    if [ -n "$(git -C "$repo_path" status --porcelain 2>/dev/null || true)" ]; then
        dirty_label="*"
    fi

    echo "[${repo_name}:${branch}${dirty_label}${ahead_behind_label}]"
}

repo_lines=()
for repo_path in "${REPOS[@]}"; do
    label=$(get_repo_label "$repo_path")
    [ -n "$label" ] && repo_lines+=("$label")
done

# --- Rate limits (Pro/Max plans only; field is absent otherwise) ---
format_time_left() {
    local epoch="$1"
    if [ -z "$epoch" ] || [ "$epoch" = "null" ]; then
        return 0
    fi
    local now diff h m
    now=$(date +%s)
    diff=$((epoch - now))
    [ "$diff" -le 0 ] && return 0
    h=$((diff / 3600))
    m=$(((diff % 3600) / 60))
    echo " (resets ${h}h${m}m)"
}

five_hour=$(echo "$data" | jq -r '.rate_limits.five_hour.used_percentage // empty')
five_hour_rst=$(echo "$data" | jq -r '.rate_limits.five_hour.resets_at // empty')
weekly=$(echo "$data" | jq -r '.rate_limits.seven_day.used_percentage // empty')
weekly_rst=$(echo "$data" | jq -r '.rate_limits.seven_day.resets_at // empty')

rate_label=""
if [ -n "$five_hour" ] || [ -n "$weekly" ]; then
    if [ -n "$five_hour" ]; then
        fh=${five_hour%.*}
        c=$(color_for_pct "$fh")
        fh_str="${c}5h:${fh}%${RESET}$(format_time_left "$five_hour_rst")"
    else
        fh_str="5h:-"
    fi

    if [ -n "$weekly" ]; then
        wk=${weekly%.*}
        c=$(color_for_pct "$wk")
        wk_str="${c}wk:${wk}%${RESET}$(format_time_left "$weekly_rst")"
    else
        wk_str="wk:-"
    fi

    rate_label=" | ${fh_str} ${wk_str}"
fi

context_line="[${model}] Ctx: ${used}/${limit} (${ctx_color}${pct}%${RESET}) [${bar}]${rate_label}"

for line in "${repo_lines[@]:-}"; do
    [ -n "$line" ] && echo "$line"
done
echo "$context_line"
