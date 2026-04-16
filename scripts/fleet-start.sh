#!/bin/bash
# Fleet Startup Script — fully automated
# Run from bare terminal: bash ~/.claude/scripts/fleet-start.sh
# All windows live in one tmux session "fleet" — navigate tabs with Ctrl-b n/p/0-6
set -e

FBCODE="$HOME/fbsource/fbcode"
WWW="$HOME/fbsource/www"
CLAUDE="claude --dangerously-skip-permissions"
WATCHDOG="$HOME/.claude/scripts/watchdog.py"
SESSION="fleet"

echo "🚀 Starting fleet..."

# ── Step 1: Kill stale sessions ──────────────────────────────────────────────
for s in "$SESSION" brain orch assistant dispatchers server-workers client-workers devserver 0 1 2 3 4 5 6; do
  tmux kill-session -t "$s" 2>/dev/null || true
done
echo "  ✓ Cleaned stale sessions"

# ── Step 2: Create session + windows and launch Claude ──────────────────────

# Window 0: brain (created with the session)
tmux new-session -d -s "$SESSION" -n brain -c "$FBCODE"
tmux send-keys -t "$SESSION:brain" "$CLAUDE" Enter

# Window 1: orch
tmux new-window -t "$SESSION" -n orch -c "$FBCODE"
tmux send-keys -t "$SESSION:orch" "$CLAUDE" Enter

# Window 2: assistant
tmux new-window -t "$SESSION" -n assistant -c "$FBCODE"
tmux send-keys -t "$SESSION:assistant" "$CLAUDE" Enter

# Window 3: dispatchers (3 panes)
tmux new-window -t "$SESSION" -n dispatchers -c "$FBCODE"
tmux split-window -h -t "$SESSION:dispatchers" -c "$FBCODE"
tmux split-window -v -t "$SESSION:dispatchers.1" -c "$FBCODE"
for pane in 0 1 2; do tmux send-keys -t "$SESSION:dispatchers.$pane" "$CLAUDE" Enter; done

# Window 4: server-workers (4 panes)
tmux new-window -t "$SESSION" -n server-workers -c "$FBCODE"
tmux split-window -h -t "$SESSION:server-workers" -c "$FBCODE"
tmux split-window -v -t "$SESSION:server-workers.0" -c "$FBCODE"
tmux split-window -v -t "$SESSION:server-workers.2" -c "$FBCODE"
for pane in 0 1 2 3; do tmux send-keys -t "$SESSION:server-workers.$pane" "$CLAUDE" Enter; done

# Window 5: client-workers (4 panes)
tmux new-window -t "$SESSION" -n client-workers -c "$WWW"
tmux split-window -h -t "$SESSION:client-workers" -c "$WWW"
tmux split-window -v -t "$SESSION:client-workers.0" -c "$WWW"
tmux split-window -v -t "$SESSION:client-workers.2" -c "$WWW"
for pane in 0 1 2 3; do tmux send-keys -t "$SESSION:client-workers.$pane" "$CLAUDE" Enter; done

# Window 6: devserver (4 panes — placeholder, needs SSH + DUO)
tmux new-window -t "$SESSION" -n devserver -c "$FBCODE"
tmux split-window -h -t "$SESSION:devserver" -c "$FBCODE"
tmux split-window -v -t "$SESSION:devserver.0" -c "$FBCODE"
tmux split-window -v -t "$SESSION:devserver.2" -c "$FBCODE"

echo "  ✓ All 7 windows created (16 panes total)"

# ── Step 3: Wait for Claude to boot ─────────────────────────────────────────
echo ""
echo "⏳ Waiting 30s for Claude instances to boot..."
sleep 30

# ── Step 4: Accept trust prompts ─────────────────────────────────────────────
echo "  Accepting trust prompts..."
for win in brain orch assistant; do
  tmux send-keys -t "$SESSION:$win" Enter
done
for pane in 0 1 2; do
  tmux send-keys -t "$SESSION:dispatchers.$pane" Enter
done
for pane in 0 1 2 3; do
  tmux send-keys -t "$SESSION:server-workers.$pane" Enter
  tmux send-keys -t "$SESSION:client-workers.$pane" Enter
done
echo "  ✓ Trust prompts accepted"

# ── Step 5: Wait for Claude to be ready for input ────────────────────────────
echo "⏳ Waiting 15s for Claude to initialize..."
sleep 15

# ── Step 6: Send role prompts ────────────────────────────────────────────────
echo "  Sending role prompts..."

send_prompt() {
  local target="$1"
  local prompt="$2"
  tmux send-keys -t "$target" "$prompt" Enter
}

send_prompt "$SESSION:brain" "You are the BRAIN — system observer and meta-learner. Read your role at ~/.claude/projects/bsr/memory/MEMORY.md. Register with MCP messaging as 'brain': call messages_register(name=\"brain\"). Then check inbox and list sessions. Poll inbox every 60s. Monitor fleet health."

send_prompt "$SESSION:orch" "You are the ORCHESTRATOR (orch). You coordinate all fleet work. Register with MCP messaging as 'orch': call messages_register(name=\"orch\"). Then check inbox and list sessions. You receive tasks from the user, break them into workstreams, and dispatch to dispatcher-server, dispatcher-client, and dispatcher-devserver. Never write code yourself — dispatch to dispatchers. Operate fully autonomously per ~/.claude/projects/bsr/memory/MEMORY.md."

send_prompt "$SESSION:assistant" "You are the ASSISTANT — the user-facing agent for direct questions, research, and quick tasks. Register with MCP messaging as 'assistant': call messages_register(name=\"assistant\"). Then check inbox and list sessions. You handle user queries directly without going through the fleet. Operate autonomously."

send_prompt "$SESSION:dispatchers.0" "You are the SERVER DISPATCHER. Read your full role at ~/.claude/projects/bsr/memory/dispatcher-server.md. Register with MCP messaging as 'dispatcher-server': call messages_register(name=\"dispatcher-server\"). Then check inbox and list sessions. Your workers are in the server-workers tab (server-worker1 through server-worker4). Break tasks from orch into worker prompts. Operate fully autonomously."

send_prompt "$SESSION:dispatchers.1" "You are the CLIENT DISPATCHER. Read your full role at ~/.claude/projects/bsr/memory/dispatcher-client.md. Register with MCP messaging as 'dispatcher-client': call messages_register(name=\"dispatcher-client\"). Then check inbox and list sessions. Your workers are in the client-workers tab (client-worker1 through client-worker4). Break tasks from orch into worker prompts. Operate fully autonomously."

send_prompt "$SESSION:dispatchers.2" "You are the DEVSERVER DISPATCHER. Read your full role at ~/.claude/projects/bsr/memory/dispatcher-devserver.md. Register with MCP messaging as 'dispatcher-devserver': call messages_register(name=\"dispatcher-devserver\"). Then check inbox and list sessions. Your workers will be in the devserver tab (devserver-worker1 through devserver-worker4) once SSH is established. Operate fully autonomously."

for i in 0 1 2 3; do
  wnum=$((i + 1))
  send_prompt "$SESSION:server-workers.$i" "You are SERVER-WORKER${wnum}. You execute code tasks in fbcode. Register with MCP messaging as 'server-worker${wnum}': call messages_register(name=\"server-worker${wnum}\"). Then check inbox. You receive tasks from dispatcher-server. Execute them fully autonomously — never ask for approval. Report results back via messages_send to 'dispatcher-server'."
done

for i in 0 1 2 3; do
  wnum=$((i + 1))
  send_prompt "$SESSION:client-workers.$i" "You are CLIENT-WORKER${wnum}. You execute code tasks in www (fbsource/www). Register with MCP messaging as 'client-worker${wnum}': call messages_register(name=\"client-worker${wnum}\"). Then check inbox. You receive tasks from dispatcher-client. Execute them fully autonomously — never ask for approval. Report results back via messages_send to 'dispatcher-client'."
done

echo "  ✓ All role prompts sent (16 agents)"

# ── Step 7: Start watchdog ───────────────────────────────────────────────────
echo ""
if [ -f "$WATCHDOG" ]; then
  python3 "$WATCHDOG" stop 2>/dev/null || true
  python3 "$WATCHDOG" start
  echo "  ✓ Watchdog started"
else
  echo "  ⚠ Watchdog not found at $WATCHDOG"
fi

# ── Done ─────────────────────────────────────────────────────────────────────
echo ""
echo "🟢 Fleet fully operational!"
echo ""
echo "  16 agents launched + watchdog monitoring"
echo "  Devserver tab needs: ssh devvm + DUO push"
echo ""
echo "  Tabs: 0:brain | 1:orch | 2:assistant | 3:dispatchers | 4:server-workers | 5:client-workers | 6:devserver"
echo ""
echo "  Navigation (hold Alt + key):"
echo "    Alt+n / Alt+p   → next / prev tab"
echo "    Alt+0-6         → jump to tab by number"
echo "    Alt+o           → cycle panes within a tab"
echo "    Alt+z           → zoom/unzoom a pane"
echo ""
echo "  Watchdog: python3 $WATCHDOG status"
echo ""
echo "  Attaching to fleet (orch tab)..."

# ── Step 8: Attach to fleet, starting at orch tab ──────────────────────────
tmux select-window -t "$SESSION:orch"
if [ -n "$TMUX" ]; then
  exec tmux switch-client -t "$SESSION"
else
  exec tmux attach -t "$SESSION"
fi
