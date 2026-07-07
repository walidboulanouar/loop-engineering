#!/bin/bash
# organize.sh — make the cmux sidebar useful: colors, descriptions, ordering, status.
# Uses ONLY documented safe verbs: set-color/clear-color, set-description/
# clear-description, rename, pin/unpin, move-up/move-down/move-top, reorder.
# Requires cmux >= 0.64. NEVER calls close-* actions.
#
# Usage:
#   organize.sh color <ws> <Red|Crimson|Orange|Amber|Olive|Green|Teal|Aqua|Blue|Navy|Indigo|Purple|Magenta|Rose|Brown|Charcoal|#hex>
#   organize.sh uncolor <ws>                  # clear color
#   organize.sh desc <ws> "text"              # set sidebar description
#   organize.sh undesc <ws>                   # clear description
#   organize.sh rename <ws> "new name"
#   organize.sh pin <ws> | unpin <ws>
#   organize.sh top <ws> | up <ws> | down <ws>
#   organize.sh status                        # auto-color every workspace by its
#                                             # claude state: Green=WORKING,
#                                             # Red=BLOCKED, Blue=IDLE, none=no claude
#                                             # + description with the state detail
#   organize.sh clear                         # remove ALL colors + descriptions
DIR="$(cd "$(dirname "$0")" && pwd)"
CMD="$1"; WS="$2"; ARG="$3"
export CMUX_QUIET=1

case "$CMD" in
  color)   cmux workspace-action --action set-color --color "$ARG" --workspace "$WS";;
  uncolor) cmux workspace-action --action clear-color --workspace "$WS";;
  desc)    cmux workspace-action --action set-description --description "$ARG" --workspace "$WS";;
  undesc)  cmux workspace-action --action clear-description --workspace "$WS";;
  rename)  cmux rename-workspace --workspace "$WS" "$ARG";;
  pin)     cmux workspace-action --action pin --workspace "$WS";;
  unpin)   cmux workspace-action --action unpin --workspace "$WS";;
  top)     cmux workspace-action --action move-top --workspace "$WS";;
  up)      cmux workspace-action --action move-up --workspace "$WS";;
  down)    cmux workspace-action --action move-down --workspace "$WS";;

  status)
    echo "scanning fleet and coloring by state..."
    "$DIR/fleet-scan.sh" --json | python3 -c "
import json, sys, subprocess

best = {}  # workspace -> (rank, state, detail)
RANK = {'BLOCKED': 3, 'WORKING': 2, 'FINISHING': 2, 'IDLE': 1}
for line in sys.stdin:
    try: r = json.loads(line)
    except Exception: continue
    rank = RANK.get(r['state'], 0)
    cur = best.get(r['workspace'], (-1, '', ''))
    if rank > cur[0]:
        best[r['workspace']] = (rank, r['state'], r.get('detail', ''))

COLOR = {'BLOCKED': 'Red', 'WORKING': 'Green', 'FINISHING': 'Green', 'IDLE': 'Blue'}
for ws, (rank, state, detail) in best.items():
    color = COLOR.get(state)
    if not color: continue
    subprocess.run(['cmux', 'workspace-action', '--action', 'set-color',
                    '--color', color, '--workspace', ws], capture_output=True)
    desc = state if not detail or detail == '-' else f'{state}: {detail[:50]}'
    subprocess.run(['cmux', 'workspace-action', '--action', 'set-description',
                    '--description', desc, '--workspace', ws], capture_output=True)
    print(f'{ws}: {color} ({state})')
"
    ;;

  clear)
    cmux list-workspaces 2>/dev/null | grep -oE 'workspace:[0-9]+' | while read -r W; do
      cmux workspace-action --action clear-color --workspace "$W" >/dev/null 2>&1
      cmux workspace-action --action clear-description --workspace "$W" >/dev/null 2>&1
    done
    echo "all colors + descriptions cleared"
    ;;

  *)
    sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'
    ;;
esac
