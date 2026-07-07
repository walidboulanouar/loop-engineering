#!/bin/bash
# uninstall-hooks.sh — cleanly remove the registry hook from ~/.claude/settings.json.
# Touches ONLY entries whose command points at cc-registry-hook.sh; everything else
# in your settings (other hooks, statusline, permissions) is left untouched.
set -e
SETTINGS="$HOME/.claude/settings.json"
[ -f "$SETTINGS" ] || { echo "no settings.json found"; exit 0; }

python3 - "$SETTINGS" <<'PY'
import json, sys, shutil, time

path = sys.argv[1]
shutil.copy(path, path + ".bak-uninstall-" + time.strftime("%Y%m%d%H%M%S"))
with open(path) as f:
    settings = json.load(f)

removed = 0
hooks = settings.get("hooks", {})
for event in list(hooks.keys()):
    groups = []
    for grp in hooks[event]:
        kept = [h for h in grp.get("hooks", []) if "cc-registry-hook.sh" not in h.get("command", "")]
        removed += len(grp.get("hooks", [])) - len(kept)
        if kept:
            grp["hooks"] = kept
            groups.append(grp)
    if groups:
        hooks[event] = groups
    else:
        del hooks[event]

with open(path, "w") as f:
    json.dump(settings, f, indent=2)

print(f"removed {removed} registry hook entr(ies). Backup saved next to settings.json.")
print("existing sessions keep running; new sessions simply stop self-registering.")
PY
