#!/bin/bash
# swarm.sh — launch a fleet of FULL interactive Claude Code agents in cmux,
# one workspace each, task dispatched and verified. Interactive > headless here:
# every agent gets the complete environment (skills, MCP, CLAUDE.md, hooks) and
# any pane can be taken over by a human at any moment.
#
# Usage:
#   swarm.sh jobs.txt [options]
#   swarm.sh --job "name|cwd|prompt" [--job "..."] [options]
#
# Jobs file: one job per line ->  name | cwd | prompt
#   lines starting with # are skipped. cwd supports ~.
#
# Options:
#   --accept-edits   launch agents with --permission-mode acceptEdits
#                    (file edits flow without approval; bash still prompts)
#   --plan           launch agents in plan mode (read-only exploration)
#   --color <name>   cmux color for all workspaces (green/blue/purple/... ; >=0.61)
#   --no-dispatch    spawn + cd + claude only; do not send the prompts yet
#
# After launch: watch with agents-list.sh, babysit with /loop + agent-state.sh.
DIR="$(cd "$(dirname "$0")" && pwd)"

JOBS=()
PERM_ARGS=""
COLOR=""
DISPATCH=1

while [ $# -gt 0 ]; do
  case "$1" in
    --job) JOBS+=("$2"); shift 2;;
    --accept-edits) PERM_ARGS="--permission-mode acceptEdits"; shift;;
    --plan) PERM_ARGS="--permission-mode plan"; shift;;
    --color) COLOR="$2"; shift 2;;
    --no-dispatch) DISPATCH=0; shift;;
    *)
      if [ -f "$1" ]; then
        while IFS= read -r line; do
          case "$line" in ''|'#'*) continue;; esac
          JOBS+=("$line")
        done < "$1"
      else
        echo "unknown arg / missing jobs file: $1" >&2; exit 1
      fi
      shift;;
  esac
done

[ ${#JOBS[@]} -eq 0 ] && { sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

cmux ping >/dev/null 2>&1 || { echo "cmux not running — open /Applications/cmux.app" >&2; exit 1; }

declare -a NAMES WSS
echo "spawning ${#JOBS[@]} agent(s)..."

# PASS 1 — create all workspaces and start claude in each (parallel startup)
for job in "${JOBS[@]}"; do
  NAME="$(echo "$job" | cut -d'|' -f1 | xargs)"
  CWD="$(echo "$job" | cut -d'|' -f2 | xargs)"
  CWD="${CWD/#\~/$HOME}"
  [ -d "$CWD" ] || { echo "  SKIP $NAME: cwd not found: $CWD"; continue; }

  WS=$(cmux new-workspace | awk '{print $2}')
  cmux rename-workspace --workspace "$WS" "agent-$NAME" >/dev/null
  [ -n "$COLOR" ] && cmux workspace-action --action "color-$COLOR" --workspace "$WS" >/dev/null 2>&1

  cmux send --workspace "$WS" "cd $CWD && claude $PERM_ARGS" >/dev/null
  sleep 0.2
  cmux send-key --workspace "$WS" "enter" >/dev/null

  NAMES+=("$NAME"); WSS+=("$WS")
  echo "  spawned $NAME -> $WS ($CWD)"
done

[ ${#WSS[@]} -eq 0 ] && { echo "nothing spawned"; exit 1; }

# PASS 2 — wait for each claude to be ready, then dispatch its prompt
if [ "$DISPATCH" -eq 1 ]; then
  echo "dispatching prompts..."
  i=0
  for job in "${JOBS[@]}"; do
    NAME="$(echo "$job" | cut -d'|' -f1 | xargs)"
    # skip jobs that failed to spawn
    FOUND=""
    for k in "${!NAMES[@]}"; do [ "${NAMES[$k]}" = "$NAME" ] && FOUND="$k"; done
    [ -z "$FOUND" ] && continue
    WS="${WSS[$FOUND]}"
    PROMPT="$(echo "$job" | cut -d'|' -f3- | sed 's/^ *//')"
    [ -z "$PROMPT" ] && { echo "  $NAME: no prompt, left at idle"; continue; }

    # poll until claude is at the input prompt (max ~24s)
    READY=0
    for t in 1 2 3 4 5 6 7 8; do
      sleep 3
      if cmux read-screen --workspace "$WS" --lines 6 2>/dev/null | grep -qE 'What do you want|❯'; then
        READY=1; break
      fi
    done
    if [ "$READY" -eq 0 ]; then echo "  $NAME: claude not ready after 24s — dispatch manually"; continue; fi

    if "$DIR/send-prompt.sh" "$WS" "$PROMPT" >/dev/null 2>&1; then
      echo "  $NAME: task dispatched + verified WORKING"
    else
      echo "  $NAME: dispatch NOT verified — check: $DIR/agent-state.sh $WS"
    fi
    i=$((i+1))
  done
fi

echo ""
echo "swarm up. Control surface:"
echo "  fleet     $DIR/agents-list.sh"
echo "  state     $DIR/agent-state.sh <workspace>"
echo "  full chat $DIR/get-chat.sh <workspace>"
echo "  the end   $DIR/get-last.sh <workspace>"
echo "  babysit   /loop 2m check all swarm agents with agent-state.sh and act per playbook"
cmux notify --title "Swarm ready" --body "${#WSS[@]} agents dispatched" >/dev/null 2>&1 || true
