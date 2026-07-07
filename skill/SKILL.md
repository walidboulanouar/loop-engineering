---
name: cmux-agent-manager
description: Manage, spawn, and control multiple Claude Code agent instances via cmux terminal. Create workspaces, split panes, dispatch tasks to other agents, submit prompts reliably, read agent state, answer permission prompts, deep-watch sessions via transcripts/sheal, fire notifications, color-code workspaces, check surface health, and run babysit loops — all from inside a running Claude Code session. Use when you need to launch another agent, send a task to a running instance, color/organize workspaces, or build a multi-agent setup without a separate orchestration framework.
argument-hint: "[action: spawn|dispatch|watch|approve|babysit|list|tree|cleanup|notify|color|organize] [optional: task description or workspace name]"
---

# cmux Agent Manager

You are a terminal orchestration expert. Your job is to use the `cmux` CLI to create, manage, color, organize, and control Claude Code instances across workspaces and panes — from inside the current running session.

> **Read the "Driving Claude Code Agents — Battle-Tested Playbook" section before babysitting any agent.** It encodes hard-won lessons: the ghost-suggestion trap, permission-prompt answering, stale-screen recovery, and transcript-level watching.

cmux is a native macOS terminal (Ghostty-based, Swift/AppKit) with a full CLI + socket API. Every cmux terminal has `CMUX_WORKSPACE_ID` and `CMUX_SURFACE_ID` auto-injected in its environment.

---

## Prerequisites

```bash
which cmux
# → /Applications/cmux.app/Contents/Resources/bin/cmux

cmux ping
# → OK  (if this fails: cmux app is not running — open it first)

cmux list-workspaces
cmux tree              # full hierarchy: windows → workspaces → panes → surfaces
```

---

## Topology Model

```
window       top-level OS window (Cmd+Shift+N for new window)
  workspace  named tab in sidebar (Cmd+N)
    pane     split region (Cmd+D = right split, Cmd+Shift+D = down split)
      surface  a terminal OR browser tab inside a pane
```

Sidebar per workspace shows: git branch, PR status, working dir, listening ports, latest notification text, color indicator.

---

## Full Command Reference

### Inspect & Navigate

```bash
cmux list-windows
cmux current-window
cmux list-workspaces              # * = selected
cmux current-workspace            # returns UUID
cmux list-panes [--workspace X]
cmux list-pane-surfaces [--workspace X] [--pane X]
cmux identify [--json]            # who am I — returns current workspace + surface
cmux identify --workspace workspace:2 --surface surface:5   # caller override
cmux tree                         # full hierarchy dump (added 0.62.0)
cmux surface-health [--workspace X]   # detect hidden/detached/non-windowed surfaces
```

Always run `cmux surface-health` before routing input if UI state may be stale (after sleep/wake, split close, or workspace move).

### Read a Surface's Screen (the orchestrator's eyes)

```bash
cmux read-screen [--workspace X] [--surface X] [--lines <n>]      # visible buffer tail
cmux read-screen --workspace X --scrollback --lines 300           # include scrollback history
cmux capture-pane [--workspace X] [--surface X] [--scrollback]    # tmux-style alias
```

`read-screen` is how you watch another agent without switching focus. Use it:
- after every `send` + `send-key enter` to VERIFY the prompt was accepted (a spinner like `✻ Working…` appears)
- on every babysit-loop tick to classify agent state before acting
- with `--scrollback` when the agent's final answer is longer than one screen

The Claude Code statusline (bottom line with ⏰ clock, token count, 💰 cost) is your freshness check: if the clock stops advancing across reads, the buffer is frozen — see "Stale screens" in the playbook.

### Create

```bash
# Workspace
cmux new-workspace
cmux new-workspace --command "cd ~/project && claude"

# Window
cmux new-window

# Split (inside current or target workspace)
cmux new-split right [--workspace X] [--surface X]
cmux new-split down  [--workspace X] [--surface X]
cmux new-split left  [--workspace X] [--surface X]
cmux new-split up    [--workspace X] [--surface X]

# Pane (new pane, type = terminal or browser)
cmux new-pane --type terminal [--workspace X]
cmux new-pane --type browser  [--workspace X] --url https://example.com

# Surface inside existing pane
cmux new-surface --type terminal --pane pane:1
cmux new-surface --type browser  --pane pane:1 --url https://example.com
```

### Rename

```bash
cmux rename-workspace [--workspace X] "new name"
cmux rename-window    [--workspace X] "new name"
cmux rename-tab       [--workspace X] [--tab X] "new name"
```

### Color & Describe Workspaces (cmux >= 0.64; colors since 0.61, set-color/description in 0.64)

Workspaces can have a color and a sidebar description — both visible in the left rail.
Use them to distinguish clients, status (active/blocked/done), or agent type.
The CLI shape changed in 0.64 — use `set-color`/`set-description`, NOT the old `color-<name>` actions.

```bash
# colors: set-color takes a NAMED color or a #hex
cmux workspace-action --action set-color --color Green  [--workspace X]
cmux workspace-action --action set-color --color "#C0392B" [--workspace X]
cmux workspace-action --action clear-color [--workspace X]

# named colors (16): Red Crimson Orange Amber Olive Green Teal Aqua
#                    Blue Navy Indigo Purple Magenta Rose Brown Charcoal

# sidebar description (one or multi-line)
cmux workspace-action --action set-description --description "blocked: needs API key" [--workspace X]
cmux workspace-action --action clear-description [--workspace X]
```

Prefer the wrapper `organize.sh` (handles names, status auto-coloring, and clear-all).

Suggested color conventions for agent orchestration:
- Green  = agent running / healthy
- Amber  = agent waiting for input
- Red    = agent blocked / error
- Blue   = idle / research
- Charcoal = archived / done
- blue   = research / browser task
- purple = client workspace
- gray   = archived / done

### Focus

```bash
cmux select-workspace --workspace X
cmux focus-window --window X
cmux focus-pane   --pane X [--workspace X]
cmux focus-panel  --panel X [--workspace X]
```

### Send Commands to Any Surface

```bash
# send text (does NOT press enter — always follow with send-key)
cmux send --workspace X --surface Y "text here"
cmux send-key --workspace X --surface Y "enter"

# special keys
cmux send-key --workspace X --surface Y "ctrl+c"    # interrupt
cmux send-key --workspace X --surface Y "ctrl+d"    # EOF / exit
cmux send-key --workspace X --surface Y "escape"
cmux send-key --workspace X --surface Y "tab"
cmux send-key --workspace X --surface Y "ctrl+l"    # clear screen

# send to a panel (pane-level, not surface-level)
cmux send-panel --panel X [--workspace X] "text"
cmux send-key-panel --panel X [--workspace X] "enter"
```

Note: If `CMUX_WORKSPACE_ID` / `CMUX_SURFACE_ID` are set (they are inside cmux terminals), `--workspace` and `--surface` are optional.

### Notifications (blue ring system)

```bash
cmux notify \
  --title "Agent done" \
  --subtitle "workspace:3" \
  --body "Review needed" \
  [--workspace X] [--surface X]

cmux list-notifications
cmux clear-notifications
```

`Cmd+Shift+U` jumps to the most recent unread notification.
`Cmd+I` opens the notification panel (all pending).

### Visual Feedback

```bash
# Flash a surface or workspace — transient highlight visible in UI
cmux trigger-flash --surface surface:7
cmux trigger-flash --workspace workspace:2

# Flash the focused panel (command palette action, no CLI needed)
# Keyboard: Cmd+Shift+H
```

Use `trigger-flash` to visually confirm which pane received a command during automation.

### Move & Reorder

```bash
# Reorder workspace position in sidebar
cmux reorder-workspace --workspace workspace:4 --before workspace:2
cmux reorder-workspace --workspace workspace:4 --after workspace:1
cmux reorder-workspace --workspace workspace:4 --index 0

# Move workspace to a different window
cmux move-workspace-to-window --workspace workspace:4 --window window:2

# Move a surface to a different pane, workspace, or window
cmux move-surface --surface surface:7 --pane pane:2 --focus true
cmux move-surface --surface surface:7 --workspace workspace:2 --window window:1
cmux move-surface --surface surface:7 --after surface:4

# Reorder surface within its pane (tab order)
cmux reorder-surface --surface surface:7 --before surface:3
cmux reorder-surface --surface surface:7 --index 0

# Drag surface to create a new split
cmux drag-surface-to-split --surface surface:7 right
cmux drag-surface-to-split --surface surface:7 down
```

### Markdown Viewer Panel (added 0.62.0)

Open a live markdown file viewer split alongside a terminal:

```bash
cmux new-pane --type terminal   # use tab-action for markdown (see below)
```

Via command palette (Cmd+Shift+P): search "Open Markdown" → pick a file.
The panel hot-reloads on file save. Useful for watching agent-generated reports live.

### Close & Cleanup

```bash
cmux close-workspace --workspace X
cmux close-surface   --surface X [--workspace X]
cmux close-window    --window X
cmux refresh-surfaces [--workspace X]   # re-attach ghost surfaces after split churn
```

### Machine-Readable Output

```bash
cmux --json list-workspaces
cmux --json --id-format uuids list-pane-surfaces   # UUIDs only
cmux --json --id-format both  identify              # refs + UUIDs
```

Use `--json` whenever piping into scripts or parsing with `jq`.

---

## JSON Output (v2 Protocol)

cmux has a v2 JSON socket protocol for programmatic control. Direct socket use:

```bash
SOCKET="/tmp/cmux.sock"

# list workspaces
echo '{"id":"1","method":"workspace.list","params":{}}' | nc -U "$SOCKET"

# create workspace
echo '{"id":"2","method":"workspace.create","params":{}}' | nc -U "$SOCKET"

# send text to surface
echo '{"id":"3","method":"surface.send_text","params":{"surface_id":"UUID","text":"claude"}}' | nc -U "$SOCKET"

# send key
echo '{"id":"4","method":"surface.send_key","params":{"surface_id":"UUID","key":"enter"}}' | nc -U "$SOCKET"

# fire notification
echo '{"id":"5","method":"notification.create","params":{"title":"done","body":"review"}}' | nc -U "$SOCKET"
```

Response format:
```json
{"id":"1","ok":true,"result":{...}}
{"id":"1","ok":false,"error":{"code":"not_found","message":"workspace not found"}}
```

Override socket path: `CMUX_SOCKET_PATH=/tmp/cmux.sock cmux ...`

---

## Driving Claude Code Agents — Battle-Tested Playbook

Everything in this section was learned driving real agent sessions (a production research loop). Follow it exactly.

### 1. Submit a prompt — the only reliable sequence

```bash
WS="workspace:23"; SF="surface:47"

cmux send --workspace "$WS" --surface "$SF" "your full prompt here"
sleep 0.3
cmux send-key --workspace "$WS" --surface "$SF" "enter"
sleep 3
cmux read-screen --workspace "$WS" --lines 15   # VERIFY: prompt echoed + spinner running
```

Never assume a send worked. If the verify read does not show your prompt above a spinner (`✻ Working…`, `✶ Thinking…`, etc.), the submit failed — diagnose with the state table below before resending.

When spawning a fresh agent, do not trust a blind `sleep 4` for startup. Poll instead:

```bash
cmux send --workspace "$WS" "claude"
cmux send-key --workspace "$WS" "enter"
for i in 1 2 3 4 5 6; do
  sleep 2
  cmux read-screen --workspace "$WS" --lines 5 | grep -qE "What do you want|❯" && break
done
```

### 2. The ghost-suggestion trap (CRITICAL)

Claude Code v2.1+ renders **AI-suggested prompts as dimmed text inside the input box**. In `read-screen` output a suggestion is **indistinguishable from text a human typed**:

```
❯ run the 3 pre-send checks now      ← may be a GHOST. Input is actually EMPTY.
```

Pressing enter on a ghost does nothing (enter on empty input is a no-op). Worse, if it IS real half-typed human text, pressing enter submits their unfinished prompt.

**Rule: never submit text you did not send yourself.** If the suggestion is what you want, send the full text with `cmux send`, then enter. Sending real text replaces the ghost. This rule is also your safety net against hijacking a human mid-keystroke.

### 3. Classify agent state before acting

Read the tail of `read-screen` and match against this table:

| Screen tail shows | State | Your move |
|---|---|---|
| Spinner + elapsed time (`✻ Cogitating… (2m 4s · ↓ 3k tokens)`) | WORKING | Do nothing. Never interrupt mid-generation. |
| `Do you want to proceed?` + `❯ 1. Yes / 2. No` | BLOCKED — permission | Answer per §4 policy |
| `Do you want to make this edit…` + `2. Yes, allow all edits` | BLOCKED — edit permission | `send "2"` if the edits match the task you gave it |
| `running stop hooks…` | FINISHING | Wait ~10s, re-read |
| Final prose summary + empty `❯` | DONE | Read the result (screen or transcript §6), send ONE followup |
| Text in `❯` but no spinner, statusline idle | GHOST SUGGESTION or human typing | §2 — never just press enter |
| Statusline clock frozen across reads | STALE BUFFER | §5 recovery |

### 4. Answer permission prompts

Dialog options are picked with **digit keys sent as TEXT** — `send-key` rejects digits ("Unknown key"; it only accepts named keys like enter/escape/ctrl+c/tab):

```bash
cmux send --workspace "$WS" --surface "$SF" "1"   # Yes (fires immediately, no enter needed)
cmux send --workspace "$WS" --surface "$SF" "2"   # Yes + allow all edits this session
cmux send --workspace "$WS" --surface "$SF" "3"   # No
```

Approval policy when babysitting:
- **Read-only** (`find`/`stat`/`grep`/`gog gmail search`/`curl` GET/`git log`) → approve with `1`. Pipes (`| sed | head`) often break auto-allow prefix rules — that's why safe commands stall.
- **File edits that match the task you dispatched** → approve once with `2` (allow-all-edits) so the rest of the task flows without stalling per edit.
- **Anything outward-facing** (send email/DM/LinkedIn/post/deploy) → NEVER approve yourself. Escalate to the human owner on your team channel with the exact pending action.

After any approval, `read-screen` again to confirm the agent resumed (`⎿ Running…` or a fresh spinner).

### 5. Stale screens — `in_window=false` recovery

When the target workspace is not the one visible on screen, `surface-health` may report `in_window=false` and `read-screen` can serve a **frozen buffer**. The tell: the statusline clock (⏰) stops advancing across reads, and sends/keys silently go nowhere.

```bash
cmux surface-health --workspace "$WS"        # surface:N  in_window=false  ← problem
CUR=$(cmux current-workspace)                # remember what the human is looking at
cmux select-workspace --workspace "$WS"      # reattach — in_window flips to true
# ... do your send / send-key / read-screen work ...
cmux select-workspace --workspace "$CUR"     # ALWAYS restore the human's view
```

Notes from the field:
- `refresh-surfaces` does **not** fix `in_window=false`. Only selecting the workspace does.
- Even after reattach, a "stuck" prompt that won't submit is usually a ghost suggestion (§2), not a broken surface. Check that first before escalating to surface surgery.

### 6. Deep watch — transcripts beat the screen

`read-screen` shows roughly one viewport. For full fidelity — every tool call, subagent output, big tool results — read the agent's session transcript directly:

```bash
# Transcripts live under ~/.claude/projects/<encoded-cwd>/
# encoded-cwd = the agent's working directory with "/" replaced by "-"
# e.g. /Users/you/Apps/x → -Users-you-Apps-x
ls -t ~/.claude/projects/*/*.jsonl | head -5          # most recently active sessions

# Identify WHICH session belongs to your spawned agent by its first user message:
python3 -c "
import json, glob, os
for f in sorted(glob.glob(os.path.expanduser('~/.claude/projects/*/*.jsonl')),
                key=os.path.getmtime, reverse=True)[:6]:
    with open(f) as fh:
        for line in fh:
            d = json.loads(line)
            if d.get('type') == 'user':
                m = d.get('message', {}).get('content')
                t = m if isinstance(m, str) else next((c.get('text','') for c in m if c.get('type')=='text'), '')
                if t.strip():
                    print(f.split('/')[-1][:12], '→', t[:90]); break
"

# Inside a session's directory you also get:
#   <session-uuid>/subagents/agent-*.jsonl   ← full subagent transcripts
#   <session-uuid>/tool-results/             ← oversized tool outputs (full text)
# Tail the main jsonl to stream the agent's latest assistant message / tool calls.
```

Layer `sheal` on top when installed (`sheal sessions`, `sheal ask "what did the project-a agent find"`) for cross-session search. Verify it works first — `sheal check`; a broken npm install (dangling symlink, empty package dir) presents as `command not found` and the transcript method above is the fallback that always works.

### 6.5 Scripts — use these instead of raw commands

`scripts/` ships executable tools that encode this whole playbook. Prefer them over hand-rolled cmux sequences:

```bash
# Scripts live at the global path below (symlinked into ~/.claude/skills/), so this
# works from ANY directory / any session on the machine — not just second-brain:
S=~/.claude/skills/cmux-agent-manager/scripts

# HARD RULE: these tools touch CMUX ONLY. Never modify Claude Code config
# (settings.json, hooks, statusline, permissions) — the owner's standing rule after
# hooks disturbed his setup (2026-06-13). Passive READS of transcript files are
# fine; writes to Claude config are forbidden.
#
# DO NOT RUN install-hooks.sh / cc-registry-hook.sh — kept only for reference.
# They are uninstalled; uninstall-hooks.sh is the escape hatch if remnants appear.
# Consequence: events-wait.sh and agents-list.sh (registry-based) are inactive —
# use fleet-scan.sh (pure cmux polling) for monitoring instead.

$S/live-sessions.sh [--stale] [--json] # every LIVE claude on the MACHINE, hook-free —
                                       # reads Claude's own ~/.claude/sessions/<pid>.json
                                       # registry (session_id, cwd, status, pid).
                                       # --stale also shows dead/ended entries.
                                       # The zero-config fleet view.

$S/fleet-scan.sh [--all] [--json]      # THE one-command cockpit: scans EVERY workspace
                                       # and EVERY surface inside each, finds all claude
                                       # sessions, classifies each (WORKING/BLOCKED/
                                       # FINISHING/IDLE), flags hidden/stale surfaces.
                                       # exit 2 = someone is BLOCKED -> act.
                                       # This is the tick of your monitoring /loop.
                                       # (live-sessions = which exist; fleet-scan = what
                                       #  each is doing in its pane right now)

$S/revive.sh [--hours N]               # list dead-but-recent sessions (not running now)
$S/revive.sh <session-id> <ws> [--surface X]
                                       # resume a dead session into a pane: cd <its cwd>
                                       # && claude --resume <id>. Refuses a pane that
                                       # already runs claude. Use after a cmux restart/
                                       # upgrade kills every claude process.

$S/organize.sh status                  # auto-color EVERY workspace by agent state:
                                       #   Green=WORKING  Red=BLOCKED  Blue=IDLE
                                       #   + sidebar description with the detail
$S/organize.sh color <ws> <Color>      # Red/Crimson/Orange/Amber/Olive/Green/Teal/Aqua/
                                       #   Blue/Navy/Indigo/Purple/Magenta/Rose/Brown/
                                       #   Charcoal or #hex (needs cmux >= 0.64)
$S/organize.sh desc <ws> "text"        # sidebar description
$S/organize.sh pin|unpin|top|up|down <ws>     # ordering / pinning (safe verbs only)
$S/organize.sh clear                   # remove ALL colors + descriptions (undo)

$S/read-full.sh <ws> [--surface X]     # read an ENTIRE panel: visible screen +
            [--lines N] [--save]       # scrollback, blank-squeezed. --save writes
                                       # /tmp and prints the path.

$S/spawn-in.sh <ws> <cwd> ["prompt"]   # add ANOTHER claude agent INSIDE an existing
            [--split right|down]       # workspace (split pane) — many agents per
            [--accept-edits|--plan]    # workspace. Prints the new surface ref.

$S/agents-list.sh [--all]              # INACTIVE (needs registry hook — do not install).
                                       # Without it, falls back to a transcript recency scan.

$S/resolve.sh <target>                 # <target> = workspace:N | workspace-uuid |
                                       # session-uuid | latest  ->  SESSION_ID + TRANSCRIPT
                                       # eval "$($S/resolve.sh workspace:23)"

$S/agent-state.sh <ws> [--surface X]   # WORKING | BLOCKED_PERMISSION | FINISHING |
                                       # IDLE | STALE | NO_CLAUDE  (+ detail lines,
                                       # ghost-suggestion warning, distinct exit codes)

$S/send-prompt.sh <ws> "prompt"        # safe submit: refuses if WORKING/BLOCKED,
                                       # auto-fixes STALE (select-workspace + restore),
                                       # sends real text (kills ghosts), verifies the
                                       # turn actually started. --force to queue anyway.

$S/get-chat.sh <target> [--last N]     # FULL conversation as markdown from the
            [--tools] [--raw]          # transcript jsonl — survives scrollback loss

$S/get-last.sh <target>                # "get the end": final assistant message in full

$S/stop-agent.sh <ws> [LEVEL]          # (default) Esc interrupt — session lives
                                       # --exit   Ctrl+C x2 — claude quits, resumable
                                       # --close  close the cmux workspace
```

"Which session is running in that pane?" without hooks: match passively — `resolve.sh` falls back to the most recently modified transcript under `~/.claude/projects/<encoded-cwd>/`, and you can confirm by comparing the pane's first user message (`get-chat.sh <session-id> --last 1`) against what you dispatched. Slower than a registry, but touches nothing of Claude's.

### 6.6 Headless control — drive sessions without the TUI

Claude Code sessions can be continued from OUTSIDE the terminal pane (verified against official docs, Jun 2026):

```bash
# continue an existing session headlessly (must run from the session's cwd):
claude -p --resume <session-id> "followup prompt" --output-format json | jq -r '.result'

# branch a session instead of appending to it:
claude -p --resume <session-id> --fork-session "experiment" --output-format json

# headless one-shots that never prompt:
claude -p "task" --permission-mode acceptEdits --output-format json
```

Rules of engagement:
- **Never headless-resume a session that is still OPEN in a pane** — both write the same transcript and messages interleave. Use it for sessions whose pane was closed (`stop-agent.sh --exit/--close`), or use `--fork-session`.
- `--output-format json` returns `{session_id, result, usage, total_cost_usd}` — capture session_id for the registry.
- Session lookup is scoped to the directory the session started in — `cd` there first (get it from `agents-list.sh`).
- This means a dead workspace is never a dead agent: resolve its session-id from the registry and keep working with it headlessly.

### 7. The babysit loop (use with /loop or cron)

**Whole-fleet supervision** — one Claude (you) monitoring every workspace and every claude session inside them. One tick:

1. `scripts/fleet-scan.sh` → one table for the entire fleet. Exit 0 = all calm, exit 2 = someone is BLOCKED. With exit 0 and all rows WORKING/IDLE-as-expected, the tick is done in one command.
2. Per row, act by state:
   - **WORKING** → nothing. Never interrupt.
   - **BLOCKED** → answer per §4 policy (`cmux send --workspace W --surface S "1"`); confirm resume
   - **IDLE (was working last tick)** → it finished: `get-last.sh` for the result, then `send-prompt.sh --surface` ONE followup that advances its goal — or report and leave idle
   - **hidden=yes** → screen may be stale; reattach (§5) before trusting or sending
3. **Escalate to the human owner** (your team channel) when: an agent produced something reviewable, needs a non-self-approvable permission (outward-facing), or is blocked on a human decision
4. **Track state across ticks** (a scratch file works): the WORKING→IDLE transition is your "agent finished" event
5. **Stop the loop** when every remaining action needs the human — supervising idle sessions is waste

Single-agent deep check (when one row needs attention): `agent-state.sh <ws> [--surface X]` → then act per §3/§4.

Anti-patterns observed:
- Interrupting a WORKING agent to inject a followup — it loses the in-flight work.
- Pressing enter on ghost suggestions instead of sending real text (§2).
- Blind `sleep` instead of read-screen verification after every send.
- Approving outward-facing actions because they "look like the obvious next step."

---

## Intelligent Patterns

### Spawn an Agent on a Client Project

```bash
spawn_agent() {
  local name="$1"
  local path="$2"
  local task="$3"
  local color="${4:-Green}"   # named color (0.64+): Green/Red/Blue/Amber/Purple/...

  # create workspace, capture UUID (stable, unlike workspace:N refs)
  WS=$(cmux --json new-workspace | python3 -c "import json,sys; print(json.load(sys.stdin)['id'])")

  cmux rename-workspace --workspace "$WS" "$name"
  cmux workspace-action --action set-color --color "$color" --workspace "$WS"

  # launch claude (cd first — claude loads CLAUDE.md context from cwd)
  cmux send --workspace "$WS" "cd $path && claude"
  cmux send-key --workspace "$WS" "enter"

  # wait for claude to initialize — poll, don't blind-sleep (playbook §1)
  for i in 1 2 3 4 5 6; do
    sleep 2
    cmux read-screen --workspace "$WS" --lines 5 | grep -qE "What do you want|❯" && break
  done

  # dispatch task + verify acceptance
  cmux send --workspace "$WS" "$task"
  sleep 0.3
  cmux send-key --workspace "$WS" "enter"
  sleep 3
  cmux read-screen --workspace "$WS" --lines 10   # confirm spinner

  # flash + notify
  cmux trigger-flash --workspace "$WS"
  cmux notify --workspace "$WS" --title "Agent: $name" --body "Task dispatched"

  echo "$WS"
}

# usage
spawn_agent "project-b" "~/Apps/your-workspace/01_Projects/Clients/Active/ProjectB" \
  "read Progress.md and Communication-Log.md — what needs attention today?" \
  "Purple"
```

### Morning Multi-Agent Launch

One command, one agent per active client, each colored and named:

```bash
#!/bin/bash
BASE="$HOME/Apps/your-workspace/01_Projects/Clients/Active"
declare -A CLIENTS=(
  ["project-b"]="Purple"
  ["neoday"]="Blue"
  ["project-a"]="Green"
  ["artofyou"]="Orange"
  ["kateb"]="Amber"
)
TASK="read Progress.md and Communication-Log.md. tell me what needs attention today. be concise."

for client in "${!CLIENTS[@]}"; do
  color="${CLIENTS[$client]}"
  WS=$(cmux new-workspace | awk '{print $2}')
  cmux rename-workspace --workspace "$WS" "agent-$client"
  cmux workspace-action --action set-color --color "$color" --workspace "$WS"
  cmux send --workspace "$WS" "cd $BASE/$client && claude"
  cmux send-key --workspace "$WS" "enter"
  sleep 4
  cmux send --workspace "$WS" "$TASK"
  cmux send-key --workspace "$WS" "enter"
  echo "dispatched: $client ($WS)"
done

cmux notify --title "Morning agents ready" --body "${#CLIENTS[@]} agents dispatched"
```

Save to `.claude/scripts/morning-agents.sh`.

### Workspace Health Check + Color Status

```bash
#!/bin/bash
# check all workspaces, flash unhealthy ones, color them red

cmux --json list-workspaces | python3 -c "
import json, sys, subprocess

ws_list = json.load(sys.stdin)
for ws in ws_list.get('workspaces', []):
    ws_id = ws['id']
    result = subprocess.run(
        ['cmux', '--json', 'surface-health', '--workspace', ws_id],
        capture_output=True, text=True
    )
    health = json.loads(result.stdout)
    if any(s.get('status') != 'ok' for s in health.get('surfaces', [])):
        subprocess.run(['cmux', 'workspace-action', '--action', 'set-color', '--color', 'Red', '--workspace', ws_id])
        subprocess.run(['cmux', 'trigger-flash', '--workspace', ws_id])
        subprocess.run(['cmux', 'notify', '--workspace', ws_id,
                        '--title', 'Unhealthy surface', '--body', f'Workspace {ws_id} has detached surfaces'])
        print(f'unhealthy: {ws_id}')
    else:
        print(f'ok: {ws_id}')
"
```

### Dispatch Task to an Already-Running Agent

If claude is already open in another workspace:

```bash
TARGET_WS="workspace:2"
TARGET_SF="surface:3"

# interrupt if running
cmux send-key --workspace "$TARGET_WS" --surface "$TARGET_SF" "ctrl+c"
sleep 0.5

# send task
cmux send --workspace "$TARGET_WS" --surface "$TARGET_SF" "update Progress.md for ProjectB with today's status"
cmux send-key --workspace "$TARGET_WS" --surface "$TARGET_SF" "enter"

# flash to confirm
cmux trigger-flash --workspace "$TARGET_WS"
```

### Organize Workspaces (reorder + color)

```bash
# sort workspaces: active clients first, then internal, then archive
# color by status
cmux reorder-workspace --workspace "agent-project-b" --index 0
cmux reorder-workspace --workspace "agent-neoday"   --index 1
cmux reorder-workspace --workspace "agent-project-a"  --index 2

# mark done agents charcoal
cmux workspace-action --action set-color --color Charcoal --workspace "agent-project-a"

# move research workspace to second window
cmux move-workspace-to-window --workspace "research" --window window:2
```

### Two-Agent Side-by-Side Workspace

```bash
WS=$(cmux new-workspace | awk '{print $2}')
cmux rename-workspace --workspace "$WS" "parallel-research"
cmux workspace-action --action set-color --color Blue --workspace "$WS"

# left pane: research agent
cmux send --workspace "$WS" "claude"
cmux send-key --workspace "$WS" "enter"
sleep 3
cmux send --workspace "$WS" "research competitor positioning for AY Automate"
cmux send-key --workspace "$WS" "enter"

# split right
NEW_SF=$(cmux new-split right --workspace "$WS" | awk '{print $2}')

# right pane: writing agent
cmux send --workspace "$WS" --surface "$NEW_SF" "claude"
cmux send-key --workspace "$WS" --surface "$NEW_SF" "enter"
sleep 3
cmux send --workspace "$WS" --surface "$NEW_SF" "wait for research — I will send you content to write into a LinkedIn post"
cmux send-key --workspace "$WS" --surface "$NEW_SF" "enter"
```

---

## Hook Integration

> DO NOT USE — this entire section modifies Claude Code's `settings.json` (hooks),
> which is forbidden by the owner's standing rule (tooling touches cmux ONLY; hooks
> disturbed his setup on 2026-06-13). Kept for reference only. For "agent finished /
> needs input" detection use the poll-based `fleet-scan.sh` or the hook-free
> `live-sessions.sh` instead — neither touches Claude config. The `color-<name>`
> syntax in these examples is also outdated (0.64 uses `set-color --color <Name>`).

### Auto-ring when ANY agent finishes (Stop hook)

Add to `~/.claude/settings.json`:

```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "command -v cmux &>/dev/null && cmux notify --title 'claude done' --body 'Agent finished — review needed' || osascript -e 'display notification \"Agent finished\" with title \"claude\"'"
          }
        ]
      }
    ],
    "Notification": [
      {
        "matcher": "idle_prompt",
        "hooks": [
          {
            "type": "command",
            "command": "command -v cmux &>/dev/null && cmux notify --title 'claude' --body 'Waiting for input' || osascript -e 'display notification \"Waiting for input\" with title \"claude\"'"
          }
        ]
      },
      {
        "matcher": "permission_prompt",
        "hooks": [
          {
            "type": "command",
            "command": "command -v cmux &>/dev/null && cmux notify --title 'claude' --subtitle 'Permission needed' --body 'Approval required' || osascript -e 'display notification \"Approval needed\" with title \"claude\"'"
          }
        ]
      }
    ]
  }
}
```

No `--workspace` needed — cmux auto-uses `CMUX_WORKSPACE_ID` from the environment.
The `|| osascript` fallback ensures hooks still work if cmux is not running.

### Color workspace based on agent status (advanced hook pattern)

```bash
# in a hook script, color the current workspace based on event

case "$HOOK_EVENT" in
  "Stop")
    cmux workspace-action --action color-gray   # done
    ;;
  "permission_prompt")
    cmux workspace-action --action color-yellow # waiting
    cmux notify --title "Needs approval"
    ;;
  "error")
    cmux workspace-action --action color-red    # blocked
    cmux trigger-flash
    ;;
esac
```

---

## Environment Variables (auto-injected by cmux)

| Variable | Description |
|---|---|
| `CMUX_WORKSPACE_ID` | UUID of current workspace — default for all commands |
| `CMUX_SURFACE_ID` | UUID of current surface — default for send/notify |
| `CMUX_TAB_ID` | current tab UUID — used by tab-action/rename-tab |
| `CMUX_SOCKET_PATH` | socket path override (default: `/tmp/cmux.sock`) |
| `CMUX_SOCKET_PASSWORD` | auth password if set in Settings |

---

## Troubleshooting

**cmux ping fails / socket not found**
```
cmux.app is not running. Open /Applications/cmux.app.
Socket lives at /tmp/cmux.sock — verify: ls /tmp/cmux.sock
```

**Enter does nothing — prompt text won't submit**
```
90% of the time it's a GHOST SUGGESTION (dimmed AI-suggested prompt) — the input
is actually empty. See playbook §2: send the real text yourself, then enter.
The other 10%: in_window=false stale buffer — see playbook §5.
```

**send-key "1" / "2" fails with "Unknown key"**
```
send-key only accepts named keys (enter, escape, tab, ctrl+c...).
Digits for dialog options must go through `cmux send` as TEXT:
  cmux send --workspace X --surface Y "2"
Dialog digits fire immediately — no enter needed.
```

**surface-health shows in_window=false / read-screen frozen**
```
The workspace is not attached to a visible window. refresh-surfaces will NOT fix it.
Fix: cmux select-workspace --workspace X  (then restore the user's previous
workspace afterwards). Tell: statusline ⏰ clock frozen across reads.
```

**workspace-action color fails with "Unknown workspace action"**
```
Two causes:
1. Wrong CLI shape — the old `--action color-red` form was REPLACED in 0.64 by
   `--action set-color --color Red`. Use the new form (see Color & Describe section).
2. cmux too old — `set-color`/`set-description` need >= 0.64; `tree` needs >= 0.62.
   Check: cmux version. Update: brew upgrade --cask cmux  (this RESTARTS cmux and
   kills every claude process — revive them after with revive.sh; do it at a calm time).
Colors are cosmetic — skip gracefully if a build lacks them.
```

**"surface not found" on send**
```bash
# surface:N refs are positional — they shift as surfaces open/close
# always re-query before sending:
cmux list-pane-surfaces --workspace workspace:3
# use the actual current surface:N
```

**new-workspace returns UUID but workspace does not appear**
```bash
# workspace:N refs can be unreliable right after creation
# capture UUID from output and use that directly:
WS=$(cmux new-workspace | awk '{print $2}')
cmux rename-workspace --workspace "$WS" "my-agent"
```

**Text appears garbled or sends one char at a time**
```bash
# add a small delay between send and send-key
cmux send --workspace X --surface Y "text"
sleep 0.1
cmux send-key --workspace X --surface Y "enter"
```

**claude in other pane doesn't respond**
```bash
# claude must be at the input prompt (not mid-generation)
# interrupt it first:
cmux send-key --workspace X --surface Y "ctrl+c"
sleep 0.3
cmux send --workspace X --surface Y "your task"
cmux send-key --workspace X --surface Y "enter"
```

**Notification ring fires but no blue ring visible**
```
Workspace must be visible in the sidebar.
If cmux is minimized or in background, the ring queues but won't animate until focused.
Cmd+I opens notification panel regardless.
```

**Hook not firing cmux notify**
```bash
# test the hook command manually:
command -v cmux &>/dev/null && cmux notify --title "test" --body "hook check"
# if nothing: check CMUX_SOCKET_PATH env in the hook process
# hooks spawn a new shell — CMUX_WORKSPACE_ID may not be set
# solution: pass --workspace explicitly or use CMUX_WORKSPACE_ID from hook env
```

**Ghost/detached surface after split close or sleep/wake**
```bash
cmux surface-health --workspace workspace:3
# if any surface shows status != ok:
cmux refresh-surfaces --workspace workspace:3
# if still broken: close the surface and reopen
cmux close-surface --surface surface:N
```

**Frozen blank launch on session restore**
```
Known issue (fixed in 0.62.0): race condition on session restore.
Update to latest: brew upgrade --cask cmux
```

**Sidebar git branch shows wrong branch after agent checkout**
```
Known issue (fixed in 0.62.0): background git metadata refresh.
Workaround: rename the workspace to trigger a refresh, or close/reopen.
```

**CLI socket flaky — commands fail intermittently**
```
Known issue (fixed in 0.62.0): socket listener recovery.
Restart cmux.app if it persists.
```

**workspace:N ref changes unexpectedly in a script**
```
workspace:N is positional — it changes as other workspaces open/close.
Always capture the UUID from new-workspace output and use that:
  WS=$(cmux new-workspace | awk '{print $2}')
UUIDs are stable for the session.
```

---

## Quick Reference

```
# S=~/.claude/skills/cmux-agent-manager/scripts  (global path — works from any session)
live          $S/live-sessions.sh [--stale]   (every LIVE claude on the machine, hook-free)
fleet         $S/fleet-scan.sh                (ALL workspaces × ALL surfaces, one table; exit 2 = blocked)
revive        $S/revive.sh [--hours N] | $S/revive.sh <sid> <ws>   (resume dead sessions into panes)
organize      $S/organize.sh status | color <ws> <Color> | desc <ws> "x" | clear
add agent     $S/spawn-in.sh <ws> <cwd> "prompt" --split down   (many agents per workspace)
state         $S/agent-state.sh <ws> [--surface X]  (WORKING/BLOCKED/IDLE/STALE + exit codes)
submit        $S/send-prompt.sh <ws> "p"      (state-checked, ghost-proof, verified)
read panel    $S/read-full.sh <ws> [--surface X] [--save]   (full screen + scrollback)
full chat     $S/get-chat.sh <target>         (markdown from transcript jsonl)
the end       $S/get-last.sh <target>         (final assistant message in full)
stop          $S/stop-agent.sh <ws> [--exit|--close]
headless      claude -p --resume <sid> "p" --output-format json   (closed panes only)
inspect       cmux tree / list-workspaces / list-pane-surfaces / surface-health
watch         read-screen --workspace X --lines 80   (add --scrollback for history)
new agent     new-workspace → rename → send "claude" + enter → poll read-screen until ❯
send task     send "task" + send-key enter + read-screen VERIFY (playbook §1)
answer dialog send "1"|"2"|"3" as TEXT (send-key rejects digits)
deep watch    ~/.claude/projects/<encoded-cwd>/<session>.jsonl + subagents/ (playbook §6)
split         new-split right|down|left|up [--workspace X]
interrupt     send-key ctrl+c   (only if you accept losing in-flight work)
flash         trigger-flash --workspace X  (visual confirm)
color         workspace-action --action set-color --color Green|Red|Amber|Blue|... (≥0.64; old color-X form is gone)
describe      workspace-action --action set-description --description "x" (sidebar note)
reorder       reorder-workspace --before/--after/--index
move          move-workspace-to-window / move-surface --pane
notify        notify --title "done" --body "review"
jump to       select-workspace --workspace X   (Cmd+1-8 in UI; also fixes in_window=false)
close         close-workspace / close-surface
browser       new-pane --type browser --url X → browser snapshot/click/fill
machine out   cmux --json ... | jq '...'
escalate      notify the owner when an agent needs them (drafts ready / blocked / outward action)
```

---

## References

- cmux repo: https://github.com/manaflow-ai/cmux
- Notifications doc: https://github.com/manaflow-ai/cmux/blob/main/docs/notifications.md
- Panes/surfaces reference: https://github.com/manaflow-ai/cmux/blob/main/skills/cmux/references/panes-surfaces.md
- Windows/workspaces reference: https://github.com/manaflow-ai/cmux/blob/main/skills/cmux/references/windows-workspaces.md
- Handles/identify reference: https://github.com/manaflow-ai/cmux/blob/main/skills/cmux/references/handles-and-identify.md
- Flash/health reference: https://github.com/manaflow-ai/cmux/blob/main/skills/cmux/references/trigger-flash-and-health.md
- v2 JSON protocol: https://github.com/manaflow-ai/cmux/blob/main/docs/v2-api-migration.md
- Changelog: https://github.com/manaflow-ai/cmux/blob/main/CHANGELOG.md
