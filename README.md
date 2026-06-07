# claude-code-customizable-statusline

A fully customizable multi-line statusline for [Claude Code](https://claude.ai/code), with an interactive configurator to toggle fields, change colors, and reorder lines.

## Preview

```
────────────────────────────────────────
skanishks:~/Documents/my-project | ⎇ main | Claude Sonnet 4.6 (thinking: medium) | my session (v2.1.161)
context 41% [████░░░░░░] | session $0.0312 | burn $0.0008/min | 72% cache
mcp: confluence, gitlab, glean, nvbugs, slack
today $12.50 | week $42.10 | month $89.30 | retained $312.04
```

## Features

- **Identity line** — username, working directory, git branch, model name, thinking level, session name
- **Metrics line** — context bar with progress indicator, session cost, burn rate ($/min), cache hit %
- **MCP line** — all configured MCP server names
- **Cost line** — today / week / month / retained totals (bucketed by message timestamp, not file mtime)
- **Interactive configurator** — toggle any field on/off, change colors, reorder lines
- **Accurate cost tracking** — uses per-message timestamps so long-running sessions aren't double-counted on "today"
- **Subagent-aware cost** — reads root-level transcripts only, avoiding double-counting subagent sessions

## Files

| File | Purpose |
|------|---------|
| `statusline-command.sh` | Main statusline script — piped JSON in, renders output |
| `statusline-config.sh` | User config — visibility flags, line order, colors |
| `configure-statusline.sh` | Interactive configurator |

## Installation

1. Copy the files to `~/.claude/`:
   ```bash
   cp statusline-command.sh ~/.claude/
   cp statusline-config.sh ~/.claude/
   cp configure-statusline.sh ~/.claude/
   chmod +x ~/.claude/statusline-command.sh ~/.claude/configure-statusline.sh
   ```

2. Add to `~/.claude/settings.json`:
   ```json
   {
     "statusLine": {
       "enabled": true,
       "command": "bash ~/.claude/statusline-command.sh"
     }
   }
   ```

3. Start Claude Code — the statusline appears above every prompt.

## Configuration

Run the interactive configurator:
```bash
~/.claude/configure-statusline.sh
```

Or edit `~/.claude/statusline-config.sh` directly.

### Toggle fields

The configurator walks through each field grouped by line and asks yes/no:

```
── Line 1: Identity ──────────────────────
  Show username?              [Y/n]:
  Show working directory?     [Y/n]:
  Show git branch?            [Y/n]:
  Show model name?            [Y/n]:
  Show thinking level?        [Y/n]:
  Show session name?          [Y/n]:

── Line 2: Metrics ───────────────────────
  Show context bar?           [Y/n]:
  Show session cost?          [Y/n]:
  Show burn rate?             [Y/n]:
  Show cache hit %?           [Y/n]:
...
```

### Change colors

Pick from 12 presets per field — shown with live color samples in the terminal.

### Reorder lines

Swap any two lines by entering their positions (e.g. `2 4`).

## Token Pricing

Defaults to Sonnet-class pricing:

| Token type | Price |
|---|---|
| Input | $3.00 / 1M |
| Cache read | $0.30 / 1M |
| Cache write | $3.75 / 1M |
| Output | $15.00 / 1M |

Edit `_cost_from_file()` in `statusline-command.sh` to adjust for other models.

## Requirements

- macOS or Linux
- `jq` (`brew install jq`)
- `git` (for branch display)
- Claude Code CLI
