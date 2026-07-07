#!/bin/bash
# get-last.sh — "get the end": print the agent's FINAL assistant message in full.
# Works even when the answer scrolled off screen.
# Usage: get-last.sh <workspace:N | workspace-uuid | session-uuid | latest>
DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET="${1:-latest}"
eval "$("$DIR/resolve.sh" "$TARGET")"

if [ -z "$TRANSCRIPT" ] || [ ! -f "$TRANSCRIPT" ]; then
  echo "ERROR: no transcript found for '$TARGET'" >&2; exit 1
fi

python3 - "$TRANSCRIPT" <<'PY'
import json, sys

last_text = None
with open(sys.argv[1]) as f:
    for line in f:
        try: d = json.loads(line)
        except Exception: continue
        if d.get("type") != "assistant": continue
        content = d.get("message", {}).get("content")
        texts = []
        if isinstance(content, str):
            texts = [content]
        elif isinstance(content, list):
            texts = [c.get("text", "") for c in content if c.get("type") == "text"]
        joined = "\n".join(t for t in texts if t.strip())
        if joined.strip():
            last_text = joined

print(last_text or "(no assistant text found — agent may still be mid-first-turn)")
PY
