#!/bin/bash
# events-wait.sh — block until something HAPPENS in the fleet (event-driven, no polling).
# Tails ~/.cmux-agents/registry.jsonl (fed by cc-registry-hook.sh) and returns the first
# significant event newer than the cursor. Turns the /loop tick from poll-everything
# into: events-wait.sh --timeout 290 && fleet-scan.sh
#
# Usage: events-wait.sh [--timeout N] [--all]
#   significant events: Stop, Notification (idle/permission), SessionStart, SessionEnd
#   --all also reports UserPromptSubmit (noisy)
#
# Output: one JSON line per new significant event (can be several at once).
# Exit: 0 = events returned · 1 = timeout, nothing happened · 2 = permission event present
REG="$HOME/.cmux-agents/registry.jsonl"
CURSOR="$HOME/.cmux-agents/.events-cursor"
TIMEOUT=290; ALL=0
while [ $# -gt 0 ]; do
  case "$1" in
    --timeout) TIMEOUT="$2"; shift 2;;
    --all) ALL=1; shift;;
    *) shift;;
  esac
done

mkdir -p "$HOME/.cmux-agents"
touch "$REG"
[ -f "$CURSOR" ] || wc -l < "$REG" | tr -d ' ' > "$CURSOR"

START=$(date +%s)
while :; do
  POS=$(cat "$CURSOR" 2>/dev/null || echo 0)
  TOTAL=$(wc -l < "$REG" | tr -d ' ')
  if [ "$TOTAL" -gt "$POS" ]; then
    NEW=$(tail -n +"$((POS + 1))" "$REG")
    echo "$TOTAL" > "$CURSOR"
    FILTER='"event": ?"(Stop|Notification|SessionStart|SessionEnd)"'
    [ "$ALL" -eq 1 ] && FILTER='"event": ?"'
    HITS=$(printf '%s\n' "$NEW" | grep -E "$FILTER" || true)
    if [ -n "$HITS" ]; then
      printf '%s\n' "$HITS"
      printf '%s' "$HITS" | grep -Eq '"notification": ?"[^"]*permission' && exit 2
      exit 0
    fi
  fi
  [ $(( $(date +%s) - START )) -ge "$TIMEOUT" ] && { echo '{"event":"timeout"}'; exit 1; }
  sleep 2
done
