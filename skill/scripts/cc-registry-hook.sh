#!/bin/bash
# cc-registry-hook.sh — Claude Code hook that registers every session in
# ~/.cmux-agents/registry.jsonl so an orchestrator can map
# cmux workspace/surface -> session_id -> transcript_path.
#
# Install into ~/.claude/settings.json via install-hooks.sh.
# Wired to: SessionStart, UserPromptSubmit, Stop, SessionEnd, Notification.
# Reads the hook JSON payload on stdin. Never blocks the session (always exit 0).

mkdir -p "$HOME/.cmux-agents"

# capture the hook payload BEFORE the heredoc (heredoc replaces stdin for python)
CC_HOOK_PAYLOAD="$(cat 2>/dev/null)"
export CC_HOOK_PAYLOAD

python3 - <<'PY' 2>/dev/null
import json, sys, os, time

try:
    d = json.loads(os.environ.get("CC_HOOK_PAYLOAD") or "{}")
except Exception:
    d = {}

rec = {
    "ts": time.strftime("%Y-%m-%dT%H:%M:%S"),
    "event": d.get("hook_event_name", "unknown"),
    "session_id": d.get("session_id"),
    "transcript_path": d.get("transcript_path"),
    "cwd": d.get("cwd"),
    "permission_mode": d.get("permission_mode"),
    "notification": d.get("message") or d.get("matcher"),
    "cmux_workspace": os.environ.get("CMUX_WORKSPACE_ID"),
    "cmux_surface": os.environ.get("CMUX_SURFACE_ID"),
    "ppid": os.getppid(),
}

path = os.path.expanduser("~/.cmux-agents/registry.jsonl")
with open(path, "a") as f:
    f.write(json.dumps(rec) + "\n")

# keep the registry from growing unbounded: trim to last 2000 lines occasionally
try:
    if os.path.getsize(path) > 2_000_000:
        with open(path) as f:
            lines = f.readlines()[-2000:]
        with open(path, "w") as f:
            f.writelines(lines)
except Exception:
    pass
PY

exit 0
