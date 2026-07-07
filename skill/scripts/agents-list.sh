#!/bin/bash
# agents-list.sh — fleet view: every Claude Code session the registry knows about,
# mapped to its cmux workspace, cwd, state, and transcript.
# Usage: agents-list.sh [--all]   (default: only sessions seen in the last 24h)

python3 - "$@" <<'PY'
import json, os, subprocess, sys, time

reg_path = os.path.expanduser("~/.cmux-agents/registry.jsonl")
show_all = "--all" in sys.argv

if not os.path.exists(reg_path):
    print("registry empty — install hooks first: ./install-hooks.sh")
    print("falling back to transcript scan:\n")
    import glob
    cands = [c for c in glob.glob(os.path.expanduser("~/.claude/projects/*/*.jsonl"))
             if "/subagents/" not in c]
    for c in sorted(cands, key=os.path.getmtime, reverse=True)[:10]:
        age = int(time.time() - os.path.getmtime(c))
        sid = os.path.basename(c)[:-6]
        proj = c.split("/projects/")[1].split("/")[0]
        print(f"{sid[:8]}  {age//60:>4}m ago  {proj}")
    sys.exit(0)

sessions = {}
with open(reg_path) as f:
    for line in f:
        try: r = json.loads(line)
        except Exception: continue
        sid = r.get("session_id")
        if not sid: continue
        s = sessions.setdefault(sid, {})
        s.update({k: v for k, v in r.items() if v})
        s["last_event"] = r.get("event")
        s["last_ts"] = r.get("ts")

# live cmux workspaces (uuid -> name)
ws_names = {}
try:
    out = subprocess.run(["cmux", "--json", "--id-format", "both", "list-workspaces"],
                         capture_output=True, text=True, timeout=5).stdout
    for w in json.loads(out).get("workspaces", []):
        ws_names[w.get("uuid") or w.get("id")] = w.get("title") or w.get("name") or "?"
except Exception:
    pass

STATE = {
    "SessionStart": "STARTED", "UserPromptSubmit": "WORKING", "PreToolUse": "WORKING",
    "PostToolUse": "WORKING", "Stop": "IDLE", "SessionEnd": "ENDED",
}

now = time.time()
rows = []
for sid, s in sessions.items():
    ts = s.get("last_ts", "")
    try:
        age = now - time.mktime(time.strptime(ts, "%Y-%m-%dT%H:%M:%S"))
    except Exception:
        age = 0
    if not show_all and age > 86400:
        continue
    state = STATE.get(s.get("last_event"), s.get("last_event", "?"))
    if s.get("last_event") == "Notification":
        n = (s.get("notification") or "").lower()
        state = "NEEDS_APPROVAL" if "permission" in n else "IDLE"
    ws = s.get("cmux_workspace", "")
    ws_label = ws_names.get(ws, "GONE" if ws else "-")
    rows.append((age, sid, state, ws_label, ws, s.get("cwd", "?")))

if not rows:
    print("no sessions registered in the last 24h (use --all for everything)")
    sys.exit(0)

rows.sort()
print(f"{'SESSION':<10}{'STATE':<16}{'AGE':<8}{'WORKSPACE':<28}{'CWD'}")
for age, sid, state, ws_label, ws, cwd in rows:
    a = f"{int(age//60)}m" if age < 3600 else f"{int(age//3600)}h"
    cwd_short = cwd.replace(os.path.expanduser("~"), "~")
    print(f"{sid[:8]:<10}{state:<16}{a:<8}{ws_label[:26]:<28}{cwd_short}")
print(f"\n{len(rows)} session(s). Full chat: ./get-chat.sh <session-id>. End: ./get-last.sh <session-id>.")
PY
