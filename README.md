# Claude Fleet — Multi-Agent System

A tmux-based multi-agent fleet of Claude Code instances that work together via MCP messaging. One orchestrator coordinates dispatchers, who in turn manage worker agents — creating a scalable, autonomous coding fleet.

## Architecture

```
                    ┌─────────┐
                    │  Brain  │  (observer + meta-learner)
                    └────┬────┘
                         │
┌──────────┐       ┌─────┴─────┐       ┌───────────┐
│ Assistant │◄─────►│   Orch    │       │  Watchdog  │
└──────────┘       └─────┬─────┘       └───────────┘
                         │
          ┌──────────────┼──────────────┐
          │              │              │
   ┌──────┴──────┐ ┌────┴─────┐ ┌──────┴──────┐
   │ Dispatcher   │ │Dispatcher│ │ Dispatcher   │
   │   Server     │ │  Client  │ │  Devserver   │
   └──────┬──────┘ └────┬─────┘ └──────┬──────┘
          │              │              │
    ┌─────┴─────┐  ┌────┴────┐  ┌─────┴─────┐
    │ 4 Workers │  │4 Workers│  │ 4 Workers │
    │ (fbcode)  │  │ (www)   │  │ (SSH dev) │
    └───────────┘  └─────────┘  └───────────┘
```

## Roles

| Tab | Role | Purpose |
|-----|------|---------|
| 0 | **Brain** | System observer, pattern recognition, fleet health |
| 1 | **Orch** | Strategic coordinator — dispatches to dispatchers, never writes code |
| 2 | **Assistant** | Decision-maker, cross-component advisor, gate sign-offs |
| 3 | **Dispatchers** | 3 panes: server, client, devserver — break tasks into worker prompts |
| 4 | **Server Workers** | 4 panes — execute code tasks in fbcode |
| 5 | **Client Workers** | 4 panes — execute code tasks in www |
| 6 | **Devserver Workers** | 4 panes — execute tasks on Linux devserver via SSH |

## Quick Start

```bash
# 1. Install
bash install.sh

# 2. Launch the fleet
bash ~/.claude/scripts/fleet-start.sh
```

## Navigation (inside tmux)

| Shortcut | Action |
|----------|--------|
| `Alt+n` | Next tab |
| `Alt+p` | Previous tab |
| `Alt+0-6` | Jump to tab by number |
| `Alt+o` | Cycle panes within a tab |
| `Alt+z` | Zoom/unzoom a pane |

## Files

```
claude-fleet/
├── README.md                 # This file
├── install.sh                # Installer — copies files to correct locations
├── scripts/
│   ├── fleet-start.sh        # Main fleet startup script
│   └── watchdog.py           # Monitors panes for stuck prompts, crashes, SSH drops
├── memory/
│   ├── orchestrator.md       # Orch role definition
│   ├── brain.md              # Brain role definition
│   ├── assistant.md          # Assistant role definition
│   ├── dispatcher-server.md  # Server dispatcher role
│   ├── dispatcher-client.md  # Client dispatcher role
│   ├── dispatcher-devserver.md # Devserver dispatcher role
│   ├── dispatcher-template.md  # Template for new dispatchers
│   ├── ralph-loop-protocol.md  # Orch-side iteration protocol
│   └── ralph-loop-dispatcher-protocol-full.md  # Dispatcher-side iteration protocol
├── feedback/
│   ├── feedback_worker_approvals.md  # Auto-approve stuck prompts
│   └── feedback_worker_autonomous.md # Full autonomy — never ask user
└── config/
    └── tmux.conf             # tmux config with Alt- keybindings
```

## Customization

Before running, edit these to match your setup:

1. **`scripts/fleet-start.sh`** — Change `FBCODE` and `WWW` paths to your repo locations
2. **`memory/dispatcher-devserver.md`** — Change the SSH hostname to your devserver
3. **`scripts/watchdog.py`** — Adjust `WORKER_WINDOWS` mapping if you change the tab layout

## Key Concepts

### Two-Hop Dispatch
Orch → Dispatcher → Workers. Orch never writes code. Dispatchers never write code. Only workers execute.

### Ralph Loop
An iteration protocol for complex tasks. Orch sets the objective, dispatcher manages iteration cycles, workers execute. Between iterations, assistant provides PROCEED/HOLD/ADJUST decisions.

### MCP Messaging
All agents communicate via `claude-messages` MCP server. Each agent registers with a unique name and polls its inbox for tasks.

### Watchdog
Background daemon that monitors all panes for:
- Stuck permission prompts (auto-approves after 5 min)
- SSH connection drops
- Crashed Claude instances
- Bare shell prompts (agent died)

## Prerequisites

- `claude` CLI installed
- `tmux` installed
- Python 3 (for watchdog)

## MCP Messaging Setup (Required)

The fleet communicates via the `claude-messages` MCP server. **This must be configured before launching the fleet.**

### 1. Locate the server

The MCP server script is at:
```
~/fbsource/fbcode/claude-templates/components/mcps/claude-messages/server.py
```

### 2. Configure MCP

Add to `~/.claude/mcp_servers.json`:

```json
{
  "claude-messages": {
    "command": "python3",
    "args": ["/home/<YOUR_USERNAME>/fbsource/fbcode/claude-templates/components/mcps/claude-messages/server.py"]
  }
}
```

> **Note:** Replace `/home/<YOUR_USERNAME>/` with your actual home directory path. On macOS this is typically `/Users/<YOUR_USERNAME>/`.

### 3. Verify

Launch `claude` and check that `messages_register`, `messages_send`, `messages_check_inbox`, and `messages_list_sessions` tools are available.

### Troubleshooting

- **Agents can't find each other:** Ensure all Claude instances use the same `mcp_servers.json` path. The MCP server must be identical across all agents.
- **Messages not delivering:** Agents silently drop off after registration expires. The watchdog and heartbeat protocols handle re-registration, but if an agent is unresponsive, restart it.
- **After jellyfish reauth:** All agents need to re-register. The orch and brain heartbeat protocols handle this automatically.
