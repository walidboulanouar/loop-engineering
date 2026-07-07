#!/bin/bash
# send-prompt.sh — submit a prompt to a Claude Code agent in a cmux workspace, safely.
# Implements playbook §1-§3: state check first, real text (kills ghost suggestions),
# enter, then VERIFY the agent actually started working.
# Usage: send-prompt.sh <workspace:N | workspace-uuid> "<prompt>" [--surface surface:N] [--force]
#   --force   send even if state is WORKING (interrupts nothing, just queues the text)
# Exit: 0=accepted 1=refused(state) 2=submit failed verification
DIR="$(cd "$(dirname "$0")" && pwd)"
WS="$1"; PROMPT="$2"; shift 2 || true
SF_ARGS=(); FORCE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --surface) SF_ARGS=(--surface "$2"); shift 2;;
    --force) FORCE=1; shift;;
    *) shift;;
  esac
done

[ -z "$PROMPT" ] && { echo "usage: send-prompt.sh <workspace> \"prompt\""; exit 1; }

STATE="$("$DIR/agent-state.sh" "$WS" "${SF_ARGS[@]}" | head -1)"
case "$STATE" in
  WORKING|FINISHING)
    if [ "$FORCE" -eq 0 ]; then
      echo "REFUSED: agent is $STATE — wait for IDLE or pass --force to queue"; exit 1
    fi;;
  BLOCKED_PERMISSION)
    echo "REFUSED: agent is blocked on a permission prompt — answer it first (send \"1\"/\"2\"/\"3\")"; exit 1;;
  STALE)
    echo "fixing stale surface: selecting workspace $WS"
    CUR=$(cmux current-workspace 2>/dev/null)
    cmux select-workspace --workspace "$WS" >/dev/null 2>&1
    sleep 1
    RESTORE="$CUR";;
esac

cmux send --workspace "$WS" "${SF_ARGS[@]}" "$PROMPT" >/dev/null
sleep 0.4
cmux send-key --workspace "$WS" "${SF_ARGS[@]}" "enter" >/dev/null

# verify acceptance: prompt echo gone from input + spinner appears
for i in 1 2 3 4 5; do
  sleep 2
  NOW="$("$DIR/agent-state.sh" "$WS" "${SF_ARGS[@]}" | head -1)"
  if [ "$NOW" = "WORKING" ] || [ "$NOW" = "FINISHING" ]; then
    echo "ACCEPTED: agent is $NOW"
    [ -n "$RESTORE" ] && cmux select-workspace --workspace "$RESTORE" >/dev/null 2>&1
    exit 0
  fi
done

# one retry on enter (slow UIs)
cmux send-key --workspace "$WS" "${SF_ARGS[@]}" "enter" >/dev/null
sleep 3
NOW="$("$DIR/agent-state.sh" "$WS" "${SF_ARGS[@]}" | head -1)"
[ -n "$RESTORE" ] && cmux select-workspace --workspace "$RESTORE" >/dev/null 2>&1
if [ "$NOW" = "WORKING" ]; then echo "ACCEPTED: agent is WORKING (after retry)"; exit 0; fi

echo "FAILED: prompt did not start a turn (state=$NOW). Check read-screen manually."
exit 2
