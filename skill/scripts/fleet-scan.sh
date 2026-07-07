#!/bin/bash
# fleet-scan.sh — ONE command that scans EVERY workspace and EVERY surface inside
# each workspace, finds all running Claude Code sessions, and classifies each one.
# Built to be the single tick of a /loop: fast (one read per surface), one table out.
#
# Usage:
#   fleet-scan.sh           # table of all claude sessions across all workspaces
#   fleet-scan.sh --all     # include non-claude terminal surfaces too
#   fleet-scan.sh --json    # one JSON object per line (for scripting)
#
# Exit codes: 0 = nothing needs you · 2 = at least one agent BLOCKED on permission
#
# States: WORKING | BLOCKED | FINISHING | IDLE | NO_CLAUDE  (+ hidden flag when
# the workspace is not visible — screen may be stale, reattach before trusting it)

SHOW_ALL=0; JSON=0
for a in "$@"; do
  [ "$a" = "--all" ] && SHOW_ALL=1
  [ "$a" = "--json" ] && JSON=1
done

cmux ping >/dev/null 2>&1 || { echo "cmux not running" >&2; exit 1; }

BLOCKED_COUNT=0
[ "$JSON" -eq 0 ] && printf "%-26s %-12s %-10s %-8s %s\n" "WORKSPACE" "SURFACE" "STATE" "HIDDEN" "DETAIL"

# iterate workspaces (text parse — stable across cmux versions)
cmux list-workspaces | while IFS= read -r WLINE; do
  WREF=$(echo "$WLINE" | grep -oE 'workspace:[0-9]+' | head -1)
  [ -z "$WREF" ] && continue
  WNAME=$(echo "$WLINE" | sed -E 's/^[* ]*workspace:[0-9]+[[:space:]]+//; s/[[:space:]]*\[selected\]$//')

  HEALTH=$(cmux surface-health --workspace "$WREF" 2>/dev/null)

  cmux list-pane-surfaces --workspace "$WREF" 2>/dev/null | grep -oE 'surface:[0-9]+' | sort -u | \
  while IFS= read -r SREF; do
    SCREEN=$(cmux read-screen --workspace "$WREF" --surface "$SREF" --lines 30 2>/dev/null)
    [ -z "$SCREEN" ] && continue
    TAIL=$(printf '%s\n' "$SCREEN" | tail -22)

    HIDDEN="no"
    echo "$HEALTH" | grep -E "^${SREF}[[:space:]]" | grep -q "in_window=false" && HIDDEN="yes"

    # is claude running here? (statusline 🤖, startup banner, or active dialog)
    IS_CLAUDE=0
    printf '%s' "$SCREEN" | grep -qE '🤖|What do you want to work on|Do you want to (proceed|make this edit)|esc to interrupt' && IS_CLAUDE=1

    STATE="NO_CLAUDE"; DETAIL="-"
    if [ "$IS_CLAUDE" -eq 1 ]; then
      if printf '%s' "$TAIL" | grep -qE 'Do you want to (proceed|make this edit)'; then
        STATE="BLOCKED"
        DETAIL=$(printf '%s\n' "$TAIL" | grep -E '^\s*⏺?\s*(Bash|Edit|Write|Update|WebFetch)\(' | tail -1 | sed 's/^[[:space:]]*//' | cut -c1-60)
        touch /tmp/.fleet-scan-blocked.$$
      elif printf '%s' "$TAIL" | grep -q 'running stop hooks'; then
        STATE="FINISHING"
      elif printf '%s' "$TAIL" | grep -qE '^[✻✶✳✢·✽*] .+… ?\('; then
        STATE="WORKING"
        DETAIL=$(printf '%s\n' "$TAIL" | grep -E '^[✻✶✳✢·✽*] .+… ?\(' | tail -1 | cut -c1-60)
      else
        STATE="IDLE"
        GHOST=$(printf '%s\n' "$TAIL" | grep -E '^❯ .+' | tail -1 | cut -c1-55)
        [ -n "$GHOST" ] && DETAIL="input shows text (ghost? do not just press enter)"
      fi
    fi

    [ "$IS_CLAUDE" -eq 0 ] && [ "$SHOW_ALL" -eq 0 ] && continue

    if [ "$JSON" -eq 1 ]; then
      printf '{"workspace":"%s","name":"%s","surface":"%s","state":"%s","hidden":"%s","detail":"%s"}\n' \
        "$WREF" "$(echo "$WNAME" | sed 's/"/\\"/g')" "$SREF" "$STATE" "$HIDDEN" "$(echo "$DETAIL" | sed 's/"/\\"/g')"
    else
      printf "%-26s %-12s %-10s %-8s %s\n" "${WNAME:0:25}" "$SREF" "$STATE" "$HIDDEN" "$DETAIL"
    fi
  done
done

if [ -f /tmp/.fleet-scan-blocked.$$ ]; then
  rm -f /tmp/.fleet-scan-blocked.$$
  [ "$JSON" -eq 0 ] && echo "" && echo ">> at least one agent is BLOCKED — answer it: cmux send --workspace <ws> --surface <sf> \"1\""
  exit 2
fi
exit 0
