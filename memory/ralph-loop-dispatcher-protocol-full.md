# Ralph Loop Protocol (Dispatcher)

## Trigger
Orc sends you an objective with "set up Ralph Loop."

## Your Role
You manage the iteration cycle. Orc performs judgment checks between iterations.

## Auto-Accept (Critical)
Before starting the loop, ensure all agents have auto-accept enabled:
- Workers MUST run with `--dangerously-skip-permissions` or have all permissions pre-approved
- Dispatchers must auto-accept MCP and Bash tool calls
- Permission prompt blocking was the #1 bottleneck in past Ralph Loops — eliminate it

## Setup
1. Build the spec file from orc's objective
2. Choose skills: bug fix = systematic-debugging + TDD, new feature = TDD
3. Transfer spec to worker's environment, worker saves to ~/notes/spec.md

## Iteration Prompt
"Load [skills]. Read ~/notes/spec.md. Pick the next unchecked task. Execute it
fully — edit files, run tests, verify. When done, mark it [x] in the spec,
update the 'Context for Next Worker' section, print the RALPH STATUS block,
then STOP."

## Iteration Cycle
1. Send iteration prompt to worker
2. Detect worker IDLE
3. Read RALPH STATUS block from pane output
4. Write ~/notes/ralph-loop/<component>/iteration-status.md for orc
5. Wait for orc's directive (PROCEED, HOLD, or ADJUST)
6. PROCEED: send next iteration prompt
7. HOLD: wait until orc sends PROCEED
8. ADJUST: modify next prompt per orc's instructions

## Worker Status Block
=== RALPH STATUS ===
iteration: N
tasks_complete: X/Y
tasks_remaining: Z
last_task: "description"
files_touched: file1, file2
tests: N passed, N failed
cross_component_risk: LOW/MEDIUM/HIGH
blockers: none or description
=== END RALPH STATUS ===
