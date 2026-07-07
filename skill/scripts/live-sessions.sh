#!/bin/bash
# live-sessions.sh — list every LIVE Claude Code session on this machine, with zero
# hooks and zero config: Claude Code itself maintains ~/.claude/sessions/<pid>.json.
# Purely passive reads. Dead entries (pid gone) are shown with --stale.
#
# Usage: live-sessions.sh [--stale] [--json]
python3 - "$@" <<'PY'
import json, glob, os, sys, time

show_stale = "--stale" in sys.argv
as_json = "--json" in sys.argv

def alive(pid):
    try:
        os.kill(pid, 0); return True
    except Exception:
        return False

rows = []
for f in glob.glob(os.path.expanduser("~/.claude/sessions/*.json")):
    try:
        d = json.load(open(f))
    except Exception:
        continue
    pid = d.get("pid")
    if not pid: continue
    is_live = alive(pid)
    if not is_live and not show_stale: continue
    age = (time.time()*1000 - d.get("updatedAt", 0)) / 60000
    rows.append({
        "pid": pid, "live": is_live,
        "session_id": d.get("sessionId", "?"),
        "cwd": d.get("cwd", "?"),
        "status": d.get("status", "?"),
        "kind": d.get("kind", "?"),
        "updated_min_ago": round(age, 1),
    })

rows.sort(key=lambda r: r["updated_min_ago"])
if as_json:
    for r in rows: print(json.dumps(r))
else:
    home = os.path.expanduser("~")
    print(f"{'SESSION':<10}{'PID':<8}{'STATUS':<8}{'AGE':<8}{'LIVE':<6}CWD")
    for r in rows:
        print(f"{r['session_id'][:8]:<10}{r['pid']:<8}{r['status']:<8}{str(r['updated_min_ago'])+'m':<8}{'yes' if r['live'] else 'DEAD':<6}{r['cwd'].replace(home,'~')}")
    print(f"\n{len(rows)} session(s). Full chat: ./get-chat.sh <session-id> | resume a dead one: claude --resume <session-id> (from its cwd)")
PY
