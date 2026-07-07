#!/bin/bash
# get-chat.sh — dump an agent's FULL conversation as readable markdown.
# Usage:
#   get-chat.sh <workspace:N | workspace-uuid | session-uuid | latest> [--last N] [--tools] [--raw]
#     --last N   only the last N messages
#     --tools    include tool calls + truncated tool results
#     --raw      print raw jsonl lines instead of markdown
DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET="${1:-latest}"; shift || true
eval "$("$DIR/resolve.sh" "$TARGET")"

if [ -z "$TRANSCRIPT" ] || [ ! -f "$TRANSCRIPT" ]; then
  echo "ERROR: no transcript found for '$TARGET'" >&2; exit 1
fi

if [ "$1" = "--raw" ]; then cat "$TRANSCRIPT"; exit 0; fi

python3 - "$TRANSCRIPT" "$@" <<'PY'
import json, sys

path = sys.argv[1]
args = sys.argv[2:]
last_n = None
show_tools = "--tools" in args
if "--last" in args:
    try: last_n = int(args[args.index("--last") + 1])
    except Exception: pass

msgs = []
with open(path) as f:
    for line in f:
        try: d = json.loads(line)
        except Exception: continue
        t = d.get("type")
        if t not in ("user", "assistant"): continue
        m = d.get("message", {})
        content = m.get("content")
        parts = []
        if isinstance(content, str):
            if content.strip(): parts.append(("text", content))
        elif isinstance(content, list):
            for c in content:
                ct = c.get("type")
                if ct == "text" and c.get("text", "").strip():
                    parts.append(("text", c["text"]))
                elif ct == "tool_use" and show_tools:
                    inp = json.dumps(c.get("input", {}))[:300]
                    parts.append(("tool", f"{c.get('name','?')}({inp})"))
                elif ct == "tool_result" and show_tools:
                    rc = c.get("content")
                    if isinstance(rc, list):
                        rc = " ".join(x.get("text", "") for x in rc if isinstance(x, dict))
                    parts.append(("result", str(rc)[:400]))
        if parts:
            msgs.append((t, parts, d.get("timestamp", "")))

if last_n: msgs = msgs[-last_n:]

for role, parts, ts in msgs:
    label = "USER" if role == "user" else "ASSISTANT"
    print(f"\n## {label}  {ts[:19] if ts else ''}\n")
    for kind, text in parts:
        if kind == "text":
            print(text.strip())
        elif kind == "tool":
            print(f"> TOOL: {text}")
        elif kind == "result":
            print(f"> RESULT: {text}")
print(f"\n---\n[{len(msgs)} messages | {path}]")
PY
