#!/bin/bash
# revive.sh — bring dead Claude Code sessions back to life inside cmux panes.
# (e.g. after a cmux restart/upgrade killed every claude process)
#
# Usage:
#   revive.sh [--hours N]                       list revivable sessions (default: active in last 6h)
#   revive.sh <session-id> <workspace> [--surface surface:N]
#                                               resume that session in that pane:
#                                               sends: cd <cwd> && claude --resume <id>
#
# Safe: listing is read-only; reviving only types into the target pane. Resuming
# costs nothing until a new prompt is sent — the session just reopens with context.
DIR="$(cd "$(dirname "$0")" && pwd)"
export CMUX_QUIET=1

# ---- revive mode ----
if [ $# -ge 2 ] && [[ "$1" != --* ]]; then
  SID="$1"; WS="$2"; shift 2
  SF_ARGS=()
  [ "$1" = "--surface" ] && SF_ARGS=(--surface "$2")

  T=$(ls ~/.claude/projects/*/"$SID".jsonl 2>/dev/null | head -1)
  [ -z "$T" ] && { echo "no transcript found for $SID" >&2; exit 1; }
  CWD=$(grep -m1 -oE '"cwd":"[^"]+"' "$T" | head -1 | sed 's/"cwd":"//; s/"$//')
  [ -z "$CWD" ] && CWD="$HOME"

  # refuse if the pane already runs claude
  if cmux read-screen --workspace "$WS" "${SF_ARGS[@]}" --lines 25 2>/dev/null | grep -qE '🤖|esc to interrupt|✶|✻'; then
    echo "REFUSED: $WS ${SF_ARGS[*]} already has a live claude — pick an empty pane" >&2; exit 1
  fi

  cmux send --workspace "$WS" "${SF_ARGS[@]}" "cd $CWD && claude --resume $SID" >/dev/null
  sleep 0.3
  cmux send-key --workspace "$WS" "${SF_ARGS[@]}" "enter" >/dev/null
  for t in 1 2 3 4 5 6; do
    sleep 3
    if cmux read-screen --workspace "$WS" "${SF_ARGS[@]}" --lines 8 2>/dev/null | grep -qE '❯|What do you want'; then
      echo "REVIVED: $SID in $WS (cwd: $CWD)"; exit 0
    fi
  done
  echo "sent resume command but claude not confirmed yet — check: cmux read-screen --workspace $WS"
  exit 0
fi

# ---- list mode ----
HOURS=6
[ "$1" = "--hours" ] && HOURS="$2"

python3 - "$HOURS" <<'PY'
import json, glob, os, time, sys

hours = float(sys.argv[1])
home = os.path.expanduser("~")

# live session ids (claude's own registry)
live = set()
for f in glob.glob(home + "/.claude/sessions/*.json"):
    try:
        d = json.load(open(f))
        os.kill(d.get("pid", -1), 0)
        live.add(d.get("sessionId"))
    except Exception:
        pass

now = time.time()
rows = []
for t in glob.glob(home + "/.claude/projects/*/*.jsonl"):
    if "/subagents/" in t: continue
    age_h = (now - os.path.getmtime(t)) / 3600
    if age_h > hours: continue
    sid = os.path.basename(t)[:-6]
    if sid in live: continue
    cwd, first = "?", ""
    try:
        with open(t) as fh:
            for line in fh:
                d = json.loads(line)
                if cwd == "?" and d.get("cwd"): cwd = d["cwd"]
                if not first and d.get("type") == "user":
                    m = d.get("message", {}).get("content")
                    s = m if isinstance(m, str) else next((c.get("text","") for c in (m or []) if isinstance(c,dict) and c.get("type")=="text"), "")
                    if s.strip(): first = " ".join(s.split())[:70]
                if cwd != "?" and first: break
    except Exception:
        pass
    rows.append((age_h, sid, cwd.replace(home, "~"), first))

rows.sort()
if not rows:
    print(f"no dead sessions active in the last {hours}h — nothing to revive"); sys.exit(0)

print(f"REVIVABLE (active in last {hours}h, not currently running):\n")
print(f"{'SESSION-ID':<38}{'AGE':<7}{'CWD':<45}FIRST PROMPT")
for age, sid, cwd, first in rows:
    print(f"{sid:<38}{str(round(age,1))+'h':<7}{cwd[:43]:<45}{first}")
print("\nrevive one:  ./revive.sh <session-id> <workspace:N> [--surface surface:N]")
PY
