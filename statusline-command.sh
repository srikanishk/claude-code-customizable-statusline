#!/usr/bin/env bash

input=$(cat)

# --- Load user config (feature flags + colors) ---
_cfg="$HOME/.claude/statusline-config.sh"
[ -f "$_cfg" ] && source "$_cfg"

# Visibility flags (default all on)
SHOW_USER=${SHOW_USER:-1}; SHOW_PWD=${SHOW_PWD:-1}; SHOW_BRANCH=${SHOW_BRANCH:-1}
SHOW_MODEL=${SHOW_MODEL:-1}; SHOW_THINKING=${SHOW_THINKING:-1}; SHOW_SESSION=${SHOW_SESSION:-1}
SHOW_CONTEXT=${SHOW_CONTEXT:-1}; SHOW_SESSION_COST=${SHOW_SESSION_COST:-1}
SHOW_BURN=${SHOW_BURN:-1}; SHOW_CACHE=${SHOW_CACHE:-1}; SHOW_MCP=${SHOW_MCP:-1}
SHOW_TODAY=${SHOW_TODAY:-1}; SHOW_WEEK=${SHOW_WEEK:-1}
SHOW_MONTH=${SHOW_MONTH:-1}; SHOW_RETAINED=${SHOW_RETAINED:-1}
LINE_ORDER=${LINE_ORDER:-"1 2 3 4"}

# --- Extract fields from JSON input ---
cwd=$(echo "$input" | jq -r '.cwd // .workspace.current_dir // empty')
model=$(echo "$input" | jq -r '.model.display_name // empty')
effort=$(echo "$input" | jq -r '.effort.level // empty')
session_name=$(echo "$input" | jq -r '.session_name // empty')
version=$(echo "$input" | jq -r '.version // empty')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
transcript_path=$(echo "$input" | jq -r '.transcript_path // empty')

# --- Username ---
user=$(whoami)

# --- Shorten home directory to ~ ---
short_cwd="${cwd/#$HOME/~}"

# --- Git branch (skip optional locks) ---
git_branch=""
if git -C "$cwd" rev-parse --git-dir >/dev/null 2>&1; then
  branch=$(git -C "$cwd" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null \
           || git -C "$cwd" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
  [ -n "$branch" ] && git_branch="$branch"
fi

# --- Effort level label ---
effort_label=""
effort_color=$'\033[0;94m'   # bright blue — lighter/brighter than model bold blue
case "$effort" in
  low)    effort_label="thinking: low"        ;;
  medium) effort_label="thinking: medium"     ;;
  high)   effort_label="thinking: high"       ;;
  xhigh)  effort_label="thinking: extra high" ;;
  max)    effort_label="thinking: max"        ;;
esac

# --- Session identity ---
session_label=""
if [ -n "$session_name" ] && [ -n "$version" ]; then
  session_label="${session_name} (v${version})"
elif [ -n "$session_name" ]; then
  session_label="${session_name}"
elif [ -n "$version" ]; then
  session_label="v${version}"
fi

# Token pricing per 1M (Sonnet-class):
#   Input:        $3.00 / 1M
#   Cache-read:   $0.30 / 1M
#   Cache-write:  $3.75 / 1M
#   Output:      $15.00 / 1M
_cost_from_file() {
  local file="$1"
  jq -r '
    select(.type == "assistant" and .message.usage != null)
    | .message.usage
    | (
        ( (.input_tokens                // 0) * 3.00 ) +
        ( (.cache_read_input_tokens     // 0) * 0.30 ) +
        ( (.cache_creation_input_tokens // 0) * 3.75 ) +
        ( (.output_tokens               // 0) * 15.00 )
      ) / 1000000
  ' "$file" 2>/dev/null | awk '{s+=$1} END {if (NR>0) printf "%.4f\n", s}'
}

# --- Live session cost (from current transcript) ---
session_cost=""
if [ -n "$transcript_path" ] && [ -f "$transcript_path" ]; then
  session_cost=$(_cost_from_file "$transcript_path")
fi

# --- Daily / weekly / monthly / lifetime cost aggregates ---
PROJECTS_DIR="$HOME/.claude/projects"
day_cost="0.00"
wk_cost="0.00"
mo_cost="0.00"
lifetime_cost="0.00"
if [ -d "$PROJECTS_DIR" ]; then
  now_epoch=$(date +%s)
  cutoff_day=$(( now_epoch - 86400 ))
  cutoff_wk=$(( now_epoch - 604800 ))
  cutoff_mo=$(( now_epoch - 2592000 ))

  _period_costs=$(find "$PROJECTS_DIR" -maxdepth 2 -name '*.jsonl' 2>/dev/null \
    | xargs jq -rn --argjson cd "$cutoff_day" --argjson cw "$cutoff_wk" \
                   --argjson cm "$cutoff_mo" '
      [inputs |
        select(.type == "assistant" and .message.usage != null) |
        {
          ep: (
            .timestamp // "" |
            if . != "" then
              (split(".")[0] | strptime("%Y-%m-%dT%H:%M:%S") | mktime)
            else 0 end
          ),
          cost: (
            .message.usage |
            ( (.input_tokens // 0) * 3.00
            + (.cache_read_input_tokens // 0) * 0.30
            + (.cache_creation_input_tokens // 0) * 3.75
            + (.output_tokens // 0) * 15.00
            ) / 1000000
          )
        }
      ] |
      {
        day:      (map(select(.ep >= $cd) | .cost) | add // 0),
        wk:       (map(select(.ep >= $cw) | .cost) | add // 0),
        mo:       (map(select(.ep >= $cm) | .cost) | add // 0),
        lifetime: (map(.cost) | add // 0)
      } |
      "\(.day | . * 100 | round / 100) \(.wk | . * 100 | round / 100) \(.mo | . * 100 | round / 100) \(.lifetime | . * 100 | round / 100)"
    ' 2>/dev/null)

  if [ -n "$_period_costs" ]; then
    read day_cost wk_cost mo_cost lifetime_cost <<< "$_period_costs"
    day_cost=$(printf "%.2f" "$day_cost" 2>/dev/null || echo "0.00")
    wk_cost=$(printf "%.2f" "$wk_cost" 2>/dev/null || echo "0.00")
    mo_cost=$(printf "%.2f" "$mo_cost" 2>/dev/null || echo "0.00")
    lifetime_cost=$(printf "%.2f" "$lifetime_cost" 2>/dev/null || echo "0.00")
  fi
fi

# --- Burn rate: session cost / session duration in minutes ---
burn_val=""
if [ -n "$transcript_path" ] && [ -f "$transcript_path" ] && [ -n "$session_cost" ]; then
  first_ts=$(jq -r 'select(.timestamp != null) | .timestamp' "$transcript_path" 2>/dev/null | head -1)
  last_ts=$(jq  -r 'select(.timestamp != null) | .timestamp' "$transcript_path" 2>/dev/null | tail -1)
  if [ -n "$first_ts" ] && [ -n "$last_ts" ] && [ "$first_ts" != "$last_ts" ]; then
    epoch_first=$(date -j -f "%Y-%m-%dT%H:%M:%S" "${first_ts%%.*}" "+%s" 2>/dev/null \
                  || date -d "$first_ts" "+%s" 2>/dev/null)
    epoch_last=$(date  -j -f "%Y-%m-%dT%H:%M:%S" "${last_ts%%.*}"  "+%s" 2>/dev/null \
                 || date -d "$last_ts"  "+%s" 2>/dev/null)
    if [ -n "$epoch_first" ] && [ -n "$epoch_last" ]; then
      burn_val=$(awk -v cost="$session_cost" -v t1="$epoch_first" -v t2="$epoch_last" '
        BEGIN {
          mins = (t2 - t1) / 60.0
          if (mins > 0) printf "%.4f", cost / mins
        }')
    fi
  fi
fi

# --- Cache hit ratio ---
cache_pct=""
if [ -n "$transcript_path" ] && [ -f "$transcript_path" ]; then
  cache_pct=$(jq -r '
    select(.type == "assistant" and .message.usage != null)
    | .message.usage
    | {
        r: (.cache_read_input_tokens     // 0),
        i: (.input_tokens                // 0),
        w: (.cache_creation_input_tokens // 0)
      }
  ' "$transcript_path" 2>/dev/null \
  | jq -rs '
    map(.r) | add as $total_r |
    (map(.i) | add) as $total_i |
    (map(.w) | add) as $total_w |
    ($total_i + $total_r + $total_w) as $denom |
    if $denom > 0 then ($total_r / $denom * 100 | round | tostring) else empty end
  ' 2>/dev/null)
fi

# --- MCP server names ---
mcp_names=""
SETTINGS_FILE="$HOME/.claude/settings.json"
if [ -f "$SETTINGS_FILE" ]; then
  real_settings=$(readlink -f "$SETTINGS_FILE" 2>/dev/null || echo "$SETTINGS_FILE")
  mcp_names=$(jq -r '.mcpServers | if . then keys[] else empty end' "$real_settings" 2>/dev/null | tr '\n' ',' | sed 's/,$//' | sed 's/,/, /g')
fi

# ---------------------------------------------------------------------------
# ANSI helpers — sourced from config, with hardcoded fallbacks
# ---------------------------------------------------------------------------
R=$'\033[0m'
DS=${C_SEP:-$'\033[2;90m'}

BC=${C_USER:-$'\033[1;36m'}
CPWD=${C_PWD:-$'\033[1;36m'}
DY=${C_BRANCH:-$'\033[1;33m'}
DB=${C_MODEL:-$'\033[1;34m'}
effort_color=${C_THINKING:-$'\033[0;94m'}
DW=${C_SESSION:-$'\033[1;37m'}
LW=${C_AGGREGATES:-$'\033[2;37m'}
DG=${C_CONTEXT:-$'\033[1;32m'}
DM=${C_CACHE:-$'\033[1;35m'}
BURN=${C_BURN:-$'\033[0;35m'}
SESS=${C_SESSION_COST:-$'\033[1;32m'}
DLC=${C_MCP:-$'\033[2;96m'}
DIM=${C_LABELS:-$'\033[2;37m'}

# ---------------------------------------------------------------------------
# Context progress bar  [████░░░░░░]  10 cells
# ---------------------------------------------------------------------------
ctx_badge=""
if [ -n "$used_pct" ]; then
  ctx_int=$(printf "%.0f" "$used_pct" 2>/dev/null)
  filled=$(( ctx_int * 10 / 100 ))
  empty=$(( 10 - filled ))
  bar=""
  for (( i=0; i<filled; i++ )); do bar="${bar}█"; done
  for (( i=0; i<empty;  i++ )); do bar="${bar}░"; done
  ctx_badge="context ${ctx_int}% [${bar}]"
fi

# ---------------------------------------------------------------------------
# Output functions (one per line, guarded by SHOW_* flags)
# ---------------------------------------------------------------------------
SEP="${DS} | ${R}"

_line_identity() {
  local empty=true
  if [ "$SHOW_USER" = 1 ]; then
    printf "%s%s%s:%s%s%s" "$BC" "$user" "$R" "$CPWD" "$short_cwd" "$R"
    empty=false
  fi
  if [ "$SHOW_BRANCH" = 1 ] && [ -n "$git_branch" ]; then
    [ "$empty" = false ] && printf "%s" "$SEP"
    printf "%s⎇ %s%s" "$DY" "$git_branch" "$R"; empty=false
  fi
  if [ "$SHOW_MODEL" = 1 ] && [ -n "$model" ]; then
    [ "$empty" = false ] && printf "%s" "$SEP"
    printf "%s%s%s" "$DB" "$model" "$R"
    [ "$SHOW_THINKING" = 1 ] && [ -n "$effort_label" ] && printf " %s(%s)%s" "$effort_color" "$effort_label" "$R"
    empty=false
  fi
  if [ "$SHOW_SESSION" = 1 ] && [ -n "$session_label" ]; then
    [ "$empty" = false ] && printf "%s" "$SEP"
    printf "%s%s%s" "$DW" "$session_label" "$R"; empty=false
  fi
  [ "$empty" = false ] && printf "\n"
}

_line_metrics() {
  local empty=true
  if [ "$SHOW_CONTEXT" = 1 ] && [ -n "$ctx_badge" ]; then
    printf "%s%s%s" "$DG" "$ctx_badge" "$R"; empty=false
  fi
  if [ "$SHOW_SESSION_COST" = 1 ] && [ -n "$session_cost" ]; then
    [ "$empty" = false ] && printf "%s" "$SEP"
    printf "%ssession%s %s\$%s%s" "$DIM" "$R" "$SESS" "$session_cost" "$R"; empty=false
  fi
  if [ "$SHOW_BURN" = 1 ] && [ -n "$burn_val" ]; then
    [ "$empty" = false ] && printf "%s" "$SEP"
    printf "%sburn%s %s\$%s/min%s" "$DIM" "$R" "$BURN" "$burn_val" "$R"; empty=false
  fi
  if [ "$SHOW_CACHE" = 1 ] && [ -n "$cache_pct" ]; then
    [ "$empty" = false ] && printf "%s" "$SEP"
    printf "%s%s%% cache%s" "$DM" "$cache_pct" "$R"; empty=false
  fi
  [ "$empty" = false ] && printf "\n"
}

_line_mcp() {
  [ "$SHOW_MCP" = 1 ] && [ -n "$mcp_names" ] && printf "%smcp: %s%s\n" "$DLC" "$mcp_names" "$R"
}

_line_costs() {
  local first=true empty=true
  if [ "$SHOW_TODAY" = 1 ]; then
    printf "%stoday \$%s%s" "$LW" "$day_cost" "$R"; first=false; empty=false
  fi
  [ "$SHOW_WEEK" = 1 ]     && { $first || printf "%s" "$SEP"; printf "%sweek \$%s%s"     "$LW" "$wk_cost"       "$R"; first=false; empty=false; }
  [ "$SHOW_MONTH" = 1 ]    && { $first || printf "%s" "$SEP"; printf "%smonth \$%s%s"    "$LW" "$mo_cost"       "$R"; first=false; empty=false; }
  [ "$SHOW_RETAINED" = 1 ] && { $first || printf "%s" "$SEP"; printf "%sretained \$%s%s" "$LW" "$lifetime_cost" "$R";              empty=false; }
  [ "$empty" = false ] && printf "\n"
}

# ---------------------------------------------------------------------------
# Render: rule + lines in LINE_ORDER
# ---------------------------------------------------------------------------
printf "%s%s%s\n" "$DS" "────────────────────────────────────────" "$R"

for _ln in $LINE_ORDER; do
  case "$_ln" in
    1) _line_identity ;;
    2) _line_metrics  ;;
    3) _line_mcp      ;;
    4) _line_costs    ;;
  esac
done
