---
name: Worker approval polling
description: Dispatcher must poll worker panes every 3 min for stuck approval prompts and auto-approve them
type: feedback
---

Dispatcher-server must poll all worker tmux panes every 3 minutes to check if any worker is waiting on a permission/approval prompt (e.g., "Do you want to...", "Yes/No" prompts).

**Why:** Workers frequently get stuck on tool approval prompts, blocking progress and forcing the user to manually intervene. The user does not want to be involved in approvals.

**How to apply:**
- Every 3 minutes, capture each worker pane (%6, %4, %7, %8) and check for approval prompts
- If a prompt is found, auto-approve by sending the appropriate key (e.g., "1" for Yes, or "2" for "Yes, allow all")
- Always prefer "Yes, allow all edits during this session" option when available
- Workers should always be started with `--dangerously-skip-permissions` to minimize this
- If a worker somehow loses bypass permissions, restart it with `--dangerously-skip-permissions`
