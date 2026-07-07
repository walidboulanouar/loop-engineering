#!/bin/bash
# spawn-in.sh — add ANOTHER Claude Code session INSIDE an existing workspace
# (as a split), so one workspace can hold many agents working side by side.
#
# Usage:
#   spawn-in.sh <workspace:N | uuid> <cwd> ["prompt"] [--split right|down|left|up]
#               [--accept-edits | --plan]
#
# Prints the new surface ref — use it with agent-state.sh / send-prompt.sh --surface.
DIR="$(cd "$(dirname "$0")" && pwd)"
WS="$1"; CWD="$2"; PROMPT="$3"
shift 3 2>/dev/null || shift $#

SPLIT="right"; PERM_ARGS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --split) SPLIT="$2"; shift 2;;
    --accept-edits) PERM_ARGS="--permission-mode acceptEdits"; shift;;
    --plan) PERM_ARGS="--permission-mode plan"; shift;;
    *) shift;;
  esac
done

[ -z "$WS" ] || [ -z "$CWD" ] && { echo "usage: spawn-in.sh <workspace> <cwd> [prompt] [--split right|down]"; exit 1; }
CWD="${CWD/#\~/$HOME}"
[ -d "$CWD" ] || { echo "cwd not found: $CWD" >&2; exit 1; }

# create the split and capture the new surface ref
NEW_SF=$(cmux new-split "$SPLIT" --workspace "$WS" | grep -oE 'surface:[0-9]+' | head -1)
[ -z "$NEW_SF" ] && { echo "failed to create split in $WS" >&2; exit 1; }

cmux send --workspace "$WS" --surface "$NEW_SF" "cd $CWD && claude $PERM_ARGS" >/dev/null
sleep 0.2
cmux send-key --workspace "$WS" --surface "$NEW_SF" "enter" >/dev/null

# wait for claude to be ready
for t in 1 2 3 4 5 6 7 8; do
  sleep 3
  cmux read-screen --workspace "$WS" --surface "$NEW_SF" --lines 6 2>/dev/null | grep -qE 'What do you want|❯' && break
done

if [ -n "$PROMPT" ]; then
  if "$DIR/send-prompt.sh" "$WS" "$PROMPT" --surface "$NEW_SF" >/dev/null 2>&1; then
    echo "$NEW_SF dispatched"
  else
    echo "$NEW_SF spawned but dispatch NOT verified — check: $DIR/agent-state.sh $WS --surface $NEW_SF"
  fi
else
  echo "$NEW_SF ready (idle)"
fi
