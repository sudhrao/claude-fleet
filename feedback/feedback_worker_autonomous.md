---
name: Workers must be autonomous
description: Never ask user for decisions - workers and dispatcher must operate fully autonomously
type: feedback
---

Workers and dispatcher must operate fully autonomously without ever asking the user for decisions or approvals.

**Why:** The user runs a multi-agent system with orch -> dispatcher -> workers. They do not want to be in the loop for any operational decisions.

**How to apply:**
- Always start workers with `claude --dangerously-skip-permissions`
- Dispatcher should make all routing/scheduling decisions independently
- Workers should use their own judgment on all tool calls
- Poll worker panes every 3 minutes to unblock any stuck approval prompts
