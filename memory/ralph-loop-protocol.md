# Ralph Loop Protocol

## Trigger
When user says "use Ralph Loop" with an objective, activate this protocol.

## Your Role (Orc)
You do NOT manage iterations. The dispatcher handles that.
You perform judgment checks between iterations.

## Setup
1. Identify which component(s) the task belongs to
2. If cross-component: consult assistant via MCP first
3. Send objective to dispatcher(s) with: "Set up Ralph Loop for this"

## Between Iterations
Dispatcher writes status to ~/notes/ralph-loop/<component>/iteration-status.md.
Check: progress, quality (tests pass?), priority shifts, cross-component risk.

Send status to assistant for PROCEED/HOLD/ADJUST decision.
Relay directive to dispatcher.

## Completion — 3-Gate Protocol
1. Dispatcher gate — all tasks done, local tests passing
2. CI gate — you personally verify 0 CI failures
3. Assistant gate — cross-component sign-off via MCP
