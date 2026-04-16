#!/usr/bin/env python3
"""
Watchdog daemon for monitoring tmux worker panes.
Detects SSH drops, stuck permission prompts, crashed Claude instances, and OD end-of-life.
"""

import json
import os
import re
import signal
import subprocess
import sys
import time
from datetime import datetime, timezone

# ── Configuration ──────────────────────────────────────────────────────────────

POLL_INTERVAL_SECONDS = 30
PERMISSION_PROMPT_TIMEOUT_SECONDS = 300  # 5 minutes

# CUSTOMIZE: Map your window numbers to component names
WORKER_WINDOWS = {
    1: "orch",
    2: "assistant",
    3: "dispatchers",
    4: "server-workers",
    5: "client-workers",
    6: "devserver-workers",
}
# CUSTOMIZE: How many panes per window
PANES_PER_WINDOW = {1: 1, 2: 1, 3: 3, 4: 4, 5: 4, 6: 4}

STATE_FILE = "/tmp/watchdog-state.json"
LOG_FILE = "/tmp/watchdog.log"
PID_FILE = "/tmp/watchdog.pid"


def _find_tmux_socket():
    """Find the tmux socket path so the daemon can talk to tmux after forking."""
    tmux_env = os.environ.get("TMUX", "")
    if tmux_env:
        return tmux_env.split(",")[0]
    uid = os.getuid()
    default = f"/tmp/tmux-{uid}/default"
    if os.path.exists(default):
        return default
    sock_dir = f"/tmp/tmux-{uid}"
    if os.path.isdir(sock_dir):
        for name in os.listdir(sock_dir):
            return os.path.join(sock_dir, name)
    return None


TMUX_SOCKET = _find_tmux_socket()

# ── Detection Patterns ────────────────────────────────────────────────────────

SSH_DROP_PATTERNS = [
    re.compile(r"transport endpoint is not connected", re.IGNORECASE),
    re.compile(r"connection reset by peer", re.IGNORECASE),
    re.compile(r"broken pipe", re.IGNORECASE),
    re.compile(r"connection closed", re.IGNORECASE),
    re.compile(r"connection timed out", re.IGNORECASE),
]

PERMISSION_PROMPT_PATTERNS = [
    re.compile(r"Allow .+\? \(y/n\)", re.IGNORECASE),
    re.compile(r"Do you want to .+\? \(y/n\)", re.IGNORECASE),
    re.compile(r"Approve\?", re.IGNORECASE),
    re.compile(r"Allow once", re.IGNORECASE),
    re.compile(r"Press Enter to approve", re.IGNORECASE),
    re.compile(r"Trust this folder\?", re.IGNORECASE),
    re.compile(r"Esc to cancel", re.IGNORECASE),
    re.compile(r"Do you want to proceed", re.IGNORECASE),
]

CRASHED_PATTERNS = [
    re.compile(r"claude: command not found"),
    re.compile(r"exited with code \d+"),
    re.compile(r"Segmentation fault"),
    re.compile(r"core dumped"),
]

BARE_SHELL_RE = re.compile(r"^\[?\w+@[\w.-]+.*\]?\s*[$#%]\s*$")


def log(msg):
    ts = datetime.now(timezone.utc).isoformat()
    with open(LOG_FILE, "a") as f:
        f.write(f"[{ts}] {msg}\n")


def _tmux_cmd(*args):
    cmd = ["tmux"]
    if TMUX_SOCKET:
        cmd.extend(["-S", TMUX_SOCKET])
    cmd.extend(args)
    return cmd


def capture_pane(window, pane):
    try:
        result = subprocess.run(
            _tmux_cmd("capture-pane", "-t", f"{window}.{pane}", "-p", "-S", "-50"),
            capture_output=True, text=True, timeout=10,
        )
        return result.stdout if result.returncode == 0 else None
    except (subprocess.TimeoutExpired, FileNotFoundError):
        return None


def send_approve(window, pane):
    try:
        subprocess.run(
            _tmux_cmd("send-keys", "-t", f"{window}.{pane}", "Enter"),
            capture_output=True, timeout=5,
        )
        time.sleep(0.5)
        subprocess.run(
            _tmux_cmd("send-keys", "-t", f"{window}.{pane}", "y", "Enter"),
            capture_output=True, timeout=5,
        )
    except (subprocess.TimeoutExpired, FileNotFoundError):
        pass


def detect_status(content):
    if content is None:
        return "unreachable", "Could not capture pane content"
    for pat in SSH_DROP_PATTERNS:
        m = pat.search(content)
        if m:
            return "ssh_drop", m.group(0)
    for pat in PERMISSION_PROMPT_PATTERNS:
        m = pat.search(content)
        if m:
            return "stuck_prompt", m.group(0)
    for pat in CRASHED_PATTERNS:
        m = pat.search(content)
        if m:
            return "crashed", m.group(0)
    lines = [l for l in content.strip().splitlines() if l.strip()]
    if lines:
        last_line = lines[-1].strip()
        if BARE_SHELL_RE.match(last_line):
            has_statusline = any(
                "🤖" in l or "opus" in l.lower() or "sonnet" in l.lower()
                for l in lines[-5:]
            )
            if not has_statusline:
                return "crashed", f"Bare shell prompt: {last_line}"
    return "healthy", ""


_prompt_first_seen = {}
_prev_status = {}


def poll_cycle():
    now = datetime.now(timezone.utc).isoformat()
    panes = {}
    for window, component in WORKER_WINDOWS.items():
        num_panes = PANES_PER_WINDOW.get(window, 2)
        for pane in range(num_panes):
            key = f"{window}.{pane}"
            content = capture_pane(window, pane)
            status, details = detect_status(content)

            if status == "stuck_prompt":
                if key not in _prompt_first_seen:
                    _prompt_first_seen[key] = time.time()
                    log(f"[{key}/{component}] Permission prompt detected: {details}")
                elapsed = time.time() - _prompt_first_seen[key]
                if elapsed >= PERMISSION_PROMPT_TIMEOUT_SECONDS:
                    log(f"[{key}/{component}] AUTO-APPROVE after {elapsed:.0f}s")
                    send_approve(window, pane)
                    _prompt_first_seen.pop(key, None)
            else:
                _prompt_first_seen.pop(key, None)

            prev = _prev_status.get(key, "unknown")
            if prev != status:
                log(f"[{key}/{component}] {prev} -> {status}" +
                    (f": {details}" if details else ""))
                _prev_status[key] = status

            panes[key] = {
                "component": component,
                "status": status,
                "last_checked": now,
                "details": details,
            }

    state = {"timestamp": now, "panes": panes}
    tmp = STATE_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(state, f, indent=2)
    os.replace(tmp, STATE_FILE)


def cmd_start():
    if os.path.exists(PID_FILE):
        try:
            with open(PID_FILE) as f:
                old_pid = int(f.read().strip())
            os.kill(old_pid, 0)
            print(f"Watchdog already running (PID {old_pid}).")
            sys.exit(1)
        except (OSError, ValueError):
            os.remove(PID_FILE)

    pid = os.fork()
    if pid > 0:
        time.sleep(0.5)
        if os.path.exists(PID_FILE):
            with open(PID_FILE) as f:
                print(f"Watchdog started (PID {f.read().strip()}). Log: {LOG_FILE}")
        sys.exit(0)

    os.setsid()
    pid = os.fork()
    if pid > 0:
        os._exit(0)

    sys.stdin.close()
    sys.stdout = open(os.devnull, "w")
    sys.stderr = open(os.devnull, "w")
    with open(PID_FILE, "w") as f:
        f.write(str(os.getpid()))

    signal.signal(signal.SIGTERM, lambda s, f: (os.remove(PID_FILE), sys.exit(0)))
    signal.signal(signal.SIGINT, lambda s, f: (os.remove(PID_FILE), sys.exit(0)))
    log("Watchdog started.")

    while True:
        try:
            poll_cycle()
        except Exception as e:
            log(f"Poll error: {e}")
        time.sleep(POLL_INTERVAL_SECONDS)


def cmd_status():
    if not os.path.exists(STATE_FILE):
        print("No state file. Is the watchdog running?")
        sys.exit(1)
    with open(STATE_FILE) as f:
        state = json.load(f)
    running = False
    if os.path.exists(PID_FILE):
        try:
            with open(PID_FILE) as f:
                os.kill(int(f.read().strip()), 0)
            running = True
        except (OSError, ValueError):
            pass
    print(f"Watchdog: {'RUNNING' if running else 'STOPPED'}  |  Last: {state.get('timestamp')}")
    print(f"{'Pane':<8} {'Component':<16} {'Status':<14} {'Details'}")
    print("─" * 70)
    for key in sorted(state.get("panes", {})):
        p = state["panes"][key]
        icons = {"healthy": "✓", "stuck_prompt": "⏳", "ssh_drop": "✗", "crashed": "💀"}
        icon = icons.get(p["status"], "?")
        details = p.get("details", "")[:40]
        print(f"{key:<8} {p['component']:<16} {icon} {p['status']:<12} {details}")


def cmd_stop():
    if not os.path.exists(PID_FILE):
        print("Watchdog is not running.")
        sys.exit(1)
    with open(PID_FILE) as f:
        pid = int(f.read().strip())
    os.kill(pid, signal.SIGTERM)
    print(f"Watchdog stopped (PID {pid}).")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: watchdog.py {start|status|stop}")
        sys.exit(1)
    {"start": cmd_start, "status": cmd_status, "stop": cmd_stop}.get(
        sys.argv[1].lower(), lambda: print("Usage: watchdog.py {start|status|stop}")
    )()
