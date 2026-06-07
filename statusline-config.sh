#!/usr/bin/env bash
# Claude Code statusline configuration
# Edit directly or run: bash ~/.claude/configure-statusline.sh

# --- Field visibility (1 = show, 0 = hide) ---
SHOW_USER=1
SHOW_PWD=1
SHOW_BRANCH=1
SHOW_MODEL=1
SHOW_THINKING=1
SHOW_SESSION=1
SHOW_CONTEXT=1
SHOW_SESSION_COST=1
SHOW_BURN=1
SHOW_CACHE=1
SHOW_MCP=1
SHOW_TODAY=1
SHOW_WEEK=1
SHOW_MONTH=1
SHOW_RETAINED=1

# --- Line order (1=identity, 2=metrics, 3=mcp, 4=costs) ---
LINE_ORDER="1 2 3 4"

# --- Colors ---
C_USER=$'\033[1;36m'
C_PWD=$'\033[1;36m'
C_BRANCH=$'\033[1;33m'
C_MODEL=$'\033[1;34m'
C_THINKING=$'\033[0;94m'
C_SESSION=$'\033[1;37m'
C_CONTEXT=$'\033[1;32m'
C_SESSION_COST=$'\033[1;32m'
C_BURN=$'\033[0;35m'
C_CACHE=$'\033[1;35m'
C_MCP=$'\033[2;96m'
C_AGGREGATES=$'\033[2;37m'
C_SEP=$'\033[2;90m'
C_LABELS=$'\033[2;37m'
