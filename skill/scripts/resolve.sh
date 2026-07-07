#!/bin/bash
# resolve.sh — resolve "<target>" into SESSION_ID + TRANSCRIPT + WS_UUID.
# Target can be:
#   - a session UUID (36 chars with dashes)            -> direct transcript glob
#   - a cmux workspace ref (workspace:23) or UUID      -> registry lookup
#   - "latest"                                          -> most recent registered session
# Prints shell-eval'able exports. Usage:  eval "$(resolve.sh <target>)"

TARGET="$1"
REG="$HOME/.cmux-agents/registry.jsonl"

python3 - "$TARGET" <<'PY'
import json, sys, os, glob, subprocess, re

target = sys.argv[1] if len(sys.argv) > 1 else "latest"
reg_path = os.path.expanduser("~/.cmux-agents/registry.jsonl")

def out(sid, tp, ws):
    print(f'SESSION_ID="{sid or ""}"')
    print(f'TRANSCRIPT="{tp or ""}"')
    print(f'WS_UUID="{ws or ""}"')
    sys.exit(0)

def load_registry():
    rows = []
    if os.path.exists(reg_path):
        with open(reg_path) as f:
            for line in f:
                try:
                    rows.append(json.loads(line))
                except Exception:
                    pass
    return rows

uuid_re = re.compile(r"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")

# Case 1: looks like a session UUID with an existing transcript
if uuid_re.match(target):
    hits = glob.glob(os.path.expanduser(f"~/.claude/projects/*/{target.lower()}.jsonl"))
    if hits:
        out(target.lower(), hits[0], "")

# Resolve cmux workspace ref -> UUID (workspace:N refs are positional)
ws_uuid = target
if target.startswith("workspace:"):
    try:
        r = subprocess.run(["cmux", "--json", "--id-format", "both", "list-workspaces"],
                           capture_output=True, text=True, timeout=5)
        for w in json.loads(r.stdout).get("workspaces", []):
            ref = w.get("ref") or w.get("short_ref") or ""
            if ref == target or w.get("id") == target:
                ws_uuid = w.get("uuid") or w.get("id")
                break
    except Exception:
        pass

rows = load_registry()

# Case 2: registry lookup by cmux workspace UUID (or session uuid recorded there)
if target != "latest":
    matches = [r for r in rows if r.get("session_id") and (
        r.get("cmux_workspace") == ws_uuid or r.get("session_id") == target.lower())]
    if matches:
        last = matches[-1]
        out(last["session_id"], last.get("transcript_path"), last.get("cmux_workspace"))

# Case 3: latest registered session
with_sid = [r for r in rows if r.get("session_id")]
if target == "latest" and with_sid:
    last = with_sid[-1]
    out(last["session_id"], last.get("transcript_path"), last.get("cmux_workspace"))

# Fallback: most recently modified transcript on disk (registry empty / no hooks installed)
cands = glob.glob(os.path.expanduser("~/.claude/projects/*/*.jsonl"))
cands = [c for c in cands if "/subagents/" not in c]
if cands:
    newest = max(cands, key=os.path.getmtime)
    sid = os.path.basename(newest).replace(".jsonl", "")
    print('RESOLVE_FALLBACK="newest-transcript"')
    out(sid, newest, "")

print('SESSION_ID=""'); print('TRANSCRIPT=""'); print('WS_UUID=""')
PY
