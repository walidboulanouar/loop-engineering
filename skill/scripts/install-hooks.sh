#!/bin/bash
# install-hooks.sh — wire cc-registry-hook.sh into ~/.claude/settings.json so every
# Claude Code session self-registers (session_id + transcript + cwd + cmux workspace).
# Idempotent. Backs up settings.json first. Run once per machine.
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
HOOK="$DIR/cc-registry-hook.sh"
SETTINGS="$HOME/.claude/settings.json"

chmod +x "$DIR"/*.sh

python3 - "$HOOK" "$SETTINGS" <<'PY'
import json, sys, os, shutil, time

hook_script, settings_path = sys.argv[1], sys.argv[2]
cmd = hook_script  # absolute path

settings = {}
if os.path.exists(settings_path):
    shutil.copy(settings_path, settings_path + ".bak-" + time.strftime("%Y%m%d%H%M%S"))
    with open(settings_path) as f:
        settings = json.load(f)

hooks = settings.setdefault("hooks", {})
entry = {"type": "command", "command": cmd}

def ensure(event, matcher=None):
    arr = hooks.setdefault(event, [])
    for grp in arr:
        if matcher is not None and grp.get("matcher") != matcher:
            continue
        for h in grp.get("hooks", []):
            if h.get("command") == cmd:
                return False  # already installed
    grp = {"hooks": [dict(entry)]}
    if matcher is not None:
        grp["matcher"] = matcher
    arr.append(grp)
    return True

added = []
for ev in ["SessionStart", "UserPromptSubmit", "Stop", "SessionEnd"]:
    if ensure(ev): added.append(ev)
for m in ["idle_prompt", "permission_prompt"]:
    if ensure("Notification", m): added.append(f"Notification:{m}")

with open(settings_path, "w") as f:
    json.dump(settings, f, indent=2)

if added:
    print("installed registry hook for:", ", ".join(added))
else:
    print("already installed — nothing changed")
print("registry file: ~/.cmux-agents/registry.jsonl")
print("note: only NEW claude sessions register (hooks load at session start)")
PY
