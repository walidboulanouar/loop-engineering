#!/bin/bash
# read-full.sh — read an ENTIRE cmux panel: visible screen + scrollback history.
# Pure cmux read-screen. Nothing is modified anywhere.
#
# Usage:
#   read-full.sh <workspace:N | uuid> [--surface surface:N] [--lines N] [--save]
#     default: 1000 lines of scrollback + screen, blank-squeezed
#     --lines N   how deep to reach into scrollback (default 1000)
#     --save      also write to /tmp/cmux-read-<ws>-<ts>.txt and print the path
WS="$1"; shift || true
SF_ARGS=(); LINES=1000; SAVE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --surface) SF_ARGS=(--surface "$2"); shift 2;;
    --lines) LINES="$2"; shift 2;;
    --save) SAVE=1; shift;;
    *) shift;;
  esac
done
[ -z "$WS" ] && { echo "usage: read-full.sh <workspace> [--surface X] [--lines N] [--save]"; exit 1; }

OUT="$(cmux read-screen --workspace "$WS" "${SF_ARGS[@]}" --scrollback --lines "$LINES" 2>/dev/null)"
if [ -z "$OUT" ]; then
  # some builds want no --lines with --scrollback; retry plain
  OUT="$(cmux read-screen --workspace "$WS" "${SF_ARGS[@]}" --scrollback 2>/dev/null)"
fi
[ -z "$OUT" ] && { echo "ERROR: nothing readable on $WS ${SF_ARGS[*]}" >&2; exit 1; }

# squeeze runs of blank lines so the dump stays readable
CLEAN="$(printf '%s\n' "$OUT" | cat -s)"

if [ "$SAVE" -eq 1 ]; then
  F="/tmp/cmux-read-$(echo "$WS" | tr ':/' '--')-$(date +%H%M%S).txt"
  printf '%s\n' "$CLEAN" > "$F"
  echo "saved: $F ($(printf '%s\n' "$CLEAN" | wc -l | tr -d ' ') lines)"
fi
printf '%s\n' "$CLEAN"
