#!/bin/bash
# agent-state.sh — classify what a Claude Code agent in a cmux workspace is doing.
# Usage: agent-state.sh <workspace:N | workspace-uuid> [--surface surface:N]
# Output (machine-readable, first line): WORKING | BLOCKED_PERMISSION | FINISHING | IDLE | STALE | NO_CLAUDE
# Exit codes: 0=IDLE 1=WORKING 2=BLOCKED_PERMISSION 3=FINISHING 4=STALE 5=NO_CLAUDE
WS="$1"; shift || true
SF_ARGS=()
[ "$1" = "--surface" ] && SF_ARGS=(--surface "$2")

SCREEN="$(cmux read-screen --workspace "$WS" "${SF_ARGS[@]}" --lines 40 2>/dev/null)"
if [ -z "$SCREEN" ]; then echo "NO_CLAUDE"; echo "detail: read-screen returned nothing"; exit 5; fi

TAIL="$(printf '%s\n' "$SCREEN" | tail -20)"

# stale check: in_window=false + frozen clock means buffer may be frozen
HEALTH="$(cmux surface-health --workspace "$WS" 2>/dev/null)"
if echo "$HEALTH" | grep -q "in_window=false"; then
  C1=$(printf '%s\n' "$SCREEN" | grep -oE '⏰ [0-9]{2}:[0-9]{2}' | tail -1)
  sleep 2
  C2=$(cmux read-screen --workspace "$WS" "${SF_ARGS[@]}" --lines 40 2>/dev/null | grep -oE '⏰ [0-9]{2}:[0-9]{2}' | tail -1)
  SPIN1=$(printf '%s\n' "$SCREEN" | grep -cE '\([0-9]+m? ?[0-9]*s' || true)
  if [ -n "$C1" ] && [ "$C1" = "$C2" ] && [ "$SPIN1" -eq 0 ]; then
    echo "STALE"
    echo "detail: in_window=false and clock frozen at $C1 — run: cmux select-workspace --workspace $WS"
    exit 4
  fi
fi

if printf '%s' "$TAIL" | grep -qE 'Do you want to (proceed|make this edit)'; then
  echo "BLOCKED_PERMISSION"
  printf '%s\n' "$TAIL" | grep -E '^\s+(Bash|Edit|Write|Update)\(' | tail -2 | sed 's/^/detail: /'
  printf '%s\n' "$TAIL" | grep -E '^\s*❯? ?[0-9]\.' | sed 's/^/option: /'
  exit 2
fi

if printf '%s' "$TAIL" | grep -q 'running stop hooks'; then
  echo "FINISHING"; exit 3
fi

# spinner: glyph + verb + (elapsed ·  e.g. "✻ Cogitating… (2m 4s · ↓ 3k tokens)"
if printf '%s' "$TAIL" | grep -qE '^[✻✶✳✢·✽*] .+… \(' ; then
  echo "WORKING"
  printf '%s\n' "$TAIL" | grep -E '^[✻✶✳✢·✽*] .+… \(' | tail -1 | sed 's/^/detail: /'
  exit 1
fi

if printf '%s' "$SCREEN" | grep -qE '^❯|What do you want'; then
  echo "IDLE"
  # warn about possible ghost suggestion text sitting in the input box
  GHOST=$(printf '%s\n' "$TAIL" | grep -E '^❯ .+' | tail -1)
  [ -n "$GHOST" ] && echo "warning: input box shows text — may be a GHOST suggestion, do not just press enter: $GHOST"
  exit 0
fi

echo "NO_CLAUDE"
echo "detail: no claude prompt or spinner detected on screen"
exit 5
