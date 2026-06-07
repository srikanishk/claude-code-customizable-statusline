#!/usr/bin/env bash
# Interactive Claude Code statusline configurator
# Usage: bash ~/.claude/configure-statusline.sh

CONFIG="$HOME/.claude/statusline-config.sh"
STATUSLINE="$HOME/.claude/statusline-command.sh"
BOLD=$'\033[1m'
RESET=$'\033[0m'
DIM=$'\033[2;37m'
GREEN=$'\033[1;32m'
RED=$'\033[1;31m'
YELLOW=$'\033[1;33m'
CYAN=$'\033[1;36m'

# ---------------------------------------------------------------------------
# Field definitions
# ---------------------------------------------------------------------------
FIELD_KEYS=(SHOW_USER SHOW_PWD SHOW_BRANCH SHOW_MODEL SHOW_THINKING SHOW_SESSION
            SHOW_CONTEXT SHOW_SESSION_COST SHOW_BURN SHOW_CACHE SHOW_MCP
            SHOW_TODAY SHOW_WEEK SHOW_MONTH SHOW_RETAINED)
FIELD_NAMES=("user" "working directory" "git branch" "model" "thinking level"
             "session name" "context bar" "session cost" "burn rate" "cache hit %"
             "MCP servers" "today cost" "week cost" "month cost" "retained cost")

COLOR_KEYS=(C_USER C_PWD C_BRANCH C_MODEL C_THINKING C_SESSION C_CONTEXT
            C_SESSION_COST C_BURN C_CACHE C_MCP C_AGGREGATES C_SEP C_LABELS)
COLOR_NAMES=("user" "working directory" "git branch" "model" "thinking"
             "session name" "context bar" "session cost" "burn rate" "cache %"
             "MCP servers" "cost aggregates" "separator" "labels")

LINE_LABELS=(
  [1]="identity  (user | pwd | branch | model | session)"
  [2]="metrics   (context | session cost | burn | cache)"
  [3]="mcp       (MCP server names)"
  [4]="costs     (today | week | month | retained)"
)

# ---------------------------------------------------------------------------
# Color palette
# ---------------------------------------------------------------------------
PALETTE_NAMES=("bold cyan" "bold yellow" "bold blue" "bold white" "light white"
               "bold green" "bold magenta" "dim magenta" "bright blue" "dim cyan"
               "dim white" "dim grey")
PALETTE_CODES=(
  $'\033[1;36m' $'\033[1;33m' $'\033[1;34m' $'\033[1;37m' $'\033[2;37m'
  $'\033[1;32m' $'\033[1;35m' $'\033[0;35m' $'\033[0;94m' $'\033[2;96m'
  $'\033[2;37m' $'\033[2;90m'
)

# ---------------------------------------------------------------------------
# Load / save config
# ---------------------------------------------------------------------------
declare -A CFG

load_config() {
  # Defaults
  for key in "${FIELD_KEYS[@]}"; do CFG[$key]=1; done
  CFG[LINE_ORDER]="1 2 3 4"
  CFG[C_USER]=$'\033[1;36m'
  CFG[C_PWD]=$'\033[1;36m'
  CFG[C_BRANCH]=$'\033[1;33m'
  CFG[C_MODEL]=$'\033[1;34m'
  CFG[C_THINKING]=$'\033[0;94m'
  CFG[C_SESSION]=$'\033[1;37m'
  CFG[C_CONTEXT]=$'\033[1;32m'
  CFG[C_SESSION_COST]=$'\033[1;32m'
  CFG[C_BURN]=$'\033[0;35m'
  CFG[C_CACHE]=$'\033[1;35m'
  CFG[C_MCP]=$'\033[2;96m'
  CFG[C_AGGREGATES]=$'\033[2;37m'
  CFG[C_SEP]=$'\033[2;90m'
  CFG[C_LABELS]=$'\033[2;37m'

  if [ -f "$CONFIG" ]; then
    while IFS='=' read -r key val; do
      [[ "$key" =~ ^#.*$ || -z "$key" ]] && continue
      key="${key// /}"
      val="${val%$'\n'}"
      # Strip surrounding $'...' if present, interpret escape sequences
      if [[ "$val" =~ ^\$\'(.*)\'$ ]]; then
        val=$(printf '%b' "${BASH_REMATCH[1]//\\033/\\x1b}")
        val=$(echo -e "${BASH_REMATCH[1]}")
        val=$'\033'"${BASH_REMATCH[1]#\\033}"
        # Use printf to interpret \033 sequences
        val=$(printf '%b' "${BASH_REMATCH[1]}")
      else
        val="${val//\"/}"
      fi
      CFG[$key]="$val"
    done < <(grep -v '^#' "$CONFIG" | grep -v '^$')
  fi
}

save_config() {
  cat > "$CONFIG" << HEREDOC
#!/usr/bin/env bash
# Claude Code statusline configuration
# Edit directly or run: bash ~/.claude/configure-statusline.sh

# --- Field visibility (1 = show, 0 = hide) ---
SHOW_USER=${CFG[SHOW_USER]}
SHOW_PWD=${CFG[SHOW_PWD]}
SHOW_BRANCH=${CFG[SHOW_BRANCH]}
SHOW_MODEL=${CFG[SHOW_MODEL]}
SHOW_THINKING=${CFG[SHOW_THINKING]}
SHOW_SESSION=${CFG[SHOW_SESSION]}
SHOW_CONTEXT=${CFG[SHOW_CONTEXT]}
SHOW_SESSION_COST=${CFG[SHOW_SESSION_COST]}
SHOW_BURN=${CFG[SHOW_BURN]}
SHOW_CACHE=${CFG[SHOW_CACHE]}
SHOW_MCP=${CFG[SHOW_MCP]}
SHOW_TODAY=${CFG[SHOW_TODAY]}
SHOW_WEEK=${CFG[SHOW_WEEK]}
SHOW_MONTH=${CFG[SHOW_MONTH]}
SHOW_RETAINED=${CFG[SHOW_RETAINED]}

# --- Line order (1=identity, 2=metrics, 3=mcp, 4=costs) ---
LINE_ORDER="${CFG[LINE_ORDER]}"

# --- Colors ---
HEREDOC

  for key in "${COLOR_KEYS[@]}"; do
    # Re-encode as $'\033[...]' by converting ESC back to \033
    raw="${CFG[$key]}"
    encoded=$(printf '%s' "$raw" | sed 's/\x1b/\\033/g')
    echo "${key}=\$'${encoded}'" >> "$CONFIG"
  done
}

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
clear_screen() { printf '\033[2J\033[H'; }

show_header() {
  printf "%s╔══════════════════════════════════════╗%s\n" "$CYAN" "$RESET"
  printf "%s║  Claude Code Statusline Configurator  ║%s\n" "$CYAN" "$RESET"
  printf "%s╚══════════════════════════════════════╝%s\n\n" "$CYAN" "$RESET"
}

on_off() { [ "$1" = "1" ] && printf "%s ON %s" "$GREEN" "$RESET" || printf "%s OFF%s" "$RED" "$RESET"; }

# ---------------------------------------------------------------------------
# Ask helper: ask_field <key> <label>
#   Shows current state, asks Y/n, updates CFG
# ---------------------------------------------------------------------------
ask_field() {
  local key="$1" label="$2" cur ans default_hint
  cur="${CFG[$key]}"
  if [ "$cur" = "1" ]; then
    default_hint="${GREEN}Y${RESET}/n"
  else
    default_hint="y/${RED}N${RESET}"
  fi
  printf "  Show %-22s [%s]: " "$label?" "$default_hint"
  read -r ans
  if [ -z "$ans" ]; then
    : # keep current
  elif [[ "$ans" =~ ^[Yy]$ ]]; then
    CFG[$key]=1
  elif [[ "$ans" =~ ^[Nn]$ ]]; then
    CFG[$key]=0
  fi
}

# ---------------------------------------------------------------------------
# Toggle wizard — grouped by line, asks each field in order
# ---------------------------------------------------------------------------
toggle_menu() {
  clear_screen
  show_header
  printf "%sPress Enter to keep current value, or type y/n.%s\n\n" "$DIM" "$RESET"

  printf "%s── Line 1: Identity ──────────────────────%s\n" "$CYAN" "$RESET"
  ask_field SHOW_USER        "username"
  ask_field SHOW_PWD         "working directory"
  ask_field SHOW_BRANCH      "git branch"
  ask_field SHOW_MODEL       "model name"
  ask_field SHOW_THINKING    "thinking level"
  ask_field SHOW_SESSION     "session name"

  printf "\n%s── Line 2: Metrics ───────────────────────%s\n" "$CYAN" "$RESET"
  ask_field SHOW_CONTEXT     "context bar"
  ask_field SHOW_SESSION_COST "session cost"
  ask_field SHOW_BURN        "burn rate"
  ask_field SHOW_CACHE       "cache hit %"

  printf "\n%s── Line 3: MCP ───────────────────────────%s\n" "$CYAN" "$RESET"
  ask_field SHOW_MCP         "MCP servers"

  printf "\n%s── Line 4: Costs ─────────────────────────%s\n" "$CYAN" "$RESET"
  ask_field SHOW_TODAY       "today cost"
  ask_field SHOW_WEEK        "week cost"
  ask_field SHOW_MONTH       "month cost"
  ask_field SHOW_RETAINED    "retained total"

  printf "\n%sDone.%s\n" "$GREEN" "$RESET"
  sleep 0.5
}

# ---------------------------------------------------------------------------
# Color menu
# ---------------------------------------------------------------------------
pick_color() {
  local field_name="$1"
  local key="$2"
  clear_screen
  show_header
  printf "%s Change Color: %s%s\n\n" "$BOLD" "$field_name" "$RESET"
  for i in "${!PALETTE_NAMES[@]}"; do
    num=$(( i + 1 ))
    printf "  %2d. %s%-14s%s\n" "$num" "${PALETTE_CODES[$i]}" "${PALETTE_NAMES[$i]}" "$RESET"
  done
  printf "\n   b. Back\n\n"
  printf "Enter number: "
  read -r choice
  [ "$choice" = "b" ] && return
  if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le "${#PALETTE_NAMES[@]}" ]; then
    idx=$(( choice - 1 ))
    CFG[$key]="${PALETTE_CODES[$idx]}"
    printf "\n  %sColor updated.%s\n" "$GREEN" "$RESET"
    sleep 0.6
  fi
}

color_menu() {
  while true; do
    clear_screen
    show_header
    printf "%s Change Colors%s\n\n" "$BOLD" "$RESET"
    for i in "${!COLOR_KEYS[@]}"; do
      num=$(( i + 1 ))
      key="${COLOR_KEYS[$i]}"
      printf "  %2d. %s%-18s%s %sSample text%s\n" \
        "$num" "$BOLD" "${COLOR_NAMES[$i]}" "$RESET" "${CFG[$key]}" "$RESET"
    done
    printf "\n   b. Back\n\n"
    printf "Enter number to change color, or b: "
    read -r choice
    [ "$choice" = "b" ] && return
    if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le "${#COLOR_KEYS[@]}" ]; then
      idx=$(( choice - 1 ))
      pick_color "${COLOR_NAMES[$idx]}" "${COLOR_KEYS[$idx]}"
    fi
  done
}

# ---------------------------------------------------------------------------
# Reorder menu
# ---------------------------------------------------------------------------
reorder_menu() {
  while true; do
    clear_screen
    show_header
    printf "%s Reorder Lines%s\n\n" "$BOLD" "$RESET"
    local order
    read -ra order <<< "${CFG[LINE_ORDER]}"
    for i in "${!order[@]}"; do
      local ln="${order[$i]}"
      printf "  %d. %s\n" "$(( i + 1 ))" "${LINE_LABELS[$ln]}"
    done
    printf "\n  Enter two positions to swap (e.g. %s3 4%s), or b to go back: " "$YELLOW" "$RESET"
    read -r a b
    [ "$a" = "b" ] && return
    if [[ "$a" =~ ^[1-4]$ && "$b" =~ ^[1-4]$ && "$a" != "$b" ]]; then
      ia=$(( a - 1 )); ib=$(( b - 1 ))
      tmp="${order[$ia]}"
      order[$ia]="${order[$ib]}"
      order[$ib]="$tmp"
      CFG[LINE_ORDER]="${order[*]}"
      printf "\n  %sLines %s and %s swapped.%s\n" "$GREEN" "$a" "$b" "$RESET"
      sleep 0.6
    fi
  done
}

# ---------------------------------------------------------------------------
# Preview
# ---------------------------------------------------------------------------
preview() {
  clear_screen
  show_header
  printf "%s Preview%s\n\n" "$BOLD" "$RESET"
  local mock_json
  mock_json=$(cat <<'EOF'
{
  "cwd": "/Users/demo/Documents/my-project",
  "model": {"display_name": "Claude Sonnet 4.6"},
  "effort": {"level": "medium"},
  "session_name": "my session",
  "version": "2.1.161",
  "context_window": {"used_percentage": 41},
  "transcript_path": ""
}
EOF
)
  printf '%s' "$mock_json" | bash "$STATUSLINE"
  printf "\n\n  %s(Press Enter to continue)%s" "$DIM" "$RESET"
  read -r
}

# ---------------------------------------------------------------------------
# Main menu
# ---------------------------------------------------------------------------
main_menu() {
  load_config
  local dirty=false

  while true; do
    clear_screen
    show_header
    printf "  %s1.%s Toggle fields on/off\n" "$YELLOW" "$RESET"
    printf "  %s2.%s Change colors\n" "$YELLOW" "$RESET"
    printf "  %s3.%s Reorder lines\n" "$YELLOW" "$RESET"
    printf "  %s4.%s Preview\n" "$YELLOW" "$RESET"
    printf "  %s5.%s Save & exit\n" "$GREEN" "$RESET"
    printf "  %s6.%s Exit without saving\n\n" "$RED" "$RESET"
    printf "Choice: "
    read -r choice
    case "$choice" in
      1) toggle_menu;  dirty=true ;;
      2) color_menu;   dirty=true ;;
      3) reorder_menu; dirty=true ;;
      4) preview ;;
      5) save_config
         printf "\n%s  Saved to %s%s\n" "$GREEN" "$CONFIG" "$RESET"
         printf "%s  Changes take effect on your next Claude prompt.%s\n\n" "$DIM" "$RESET"
         exit 0 ;;
      6) if [ "$dirty" = true ]; then
           printf "\n  Discard unsaved changes? (y/N): "
           read -r confirm
           [ "$confirm" = "y" ] || [ "$confirm" = "Y" ] && exit 0
         else
           exit 0
         fi ;;
    esac
  done
}

main_menu
