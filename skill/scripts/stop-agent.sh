#!/bin/bash
# stop-agent.sh — stop a Claude Code agent at three escalation levels.
# Usage: stop-agent.sh <workspace:N | workspace-uuid> [--surface surface:N] [LEVEL]
# Levels:
#   (default) interrupt  — Esc: cancel the current turn, session stays alive
#   --exit               — Ctrl+C twice: quit claude, terminal stays open
#   --close              — close the whole cmux workspace (asks nothing — destructive)
WS="$1"; shift || true
SF_ARGS=(); LEVEL="interrupt"
while [ $# -gt 0 ]; do
  case "$1" in
    --surface) SF_ARGS=(--surface "$2"); shift 2;;
    --exit) LEVEL="exit"; shift;;
    --close) LEVEL="close"; shift;;
    *) shift;;
  esac
done

case "$LEVEL" in
  interrupt)
    cmux send-key --workspace "$WS" "${SF_ARGS[@]}" "escape"
    sleep 1
    echo "sent Esc (interrupt). State now:"
    "$(cd "$(dirname "$0")" && pwd)/agent-state.sh" "$WS" "${SF_ARGS[@]}" | head -1
    ;;
  exit)
    cmux send-key --workspace "$WS" "${SF_ARGS[@]}" "ctrl+c"
    sleep 0.5
    cmux send-key --workspace "$WS" "${SF_ARGS[@]}" "ctrl+c"
    echo "sent Ctrl+C twice (claude exited, terminal alive). Session is resumable:"
    echo "  claude --resume <session-id>   (find it: ./resolve.sh $WS)"
    ;;
  close)
    cmux close-workspace --workspace "$WS"
    echo "workspace closed. Transcript persists under ~/.claude/projects/ and the"
    echo "session can be revived headlessly: claude -p --resume <session-id> \"...\""
    ;;
esac
