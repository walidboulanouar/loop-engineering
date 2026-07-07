# The cmux Agent Orchestration Loop

How one Fable 5 orchestrator drives a fleet of 7 Sonnet workers through a plain terminal multiplexer,
with file-based plans, adversarial reviews, and a callback trick that removes polling entirely.
No framework, no queue service, no API between agents: just cmux, git, and markdown files.

## 1. The full loop

```mermaid
flowchart TD
    subgraph ORCH["ORCHESTRATOR -- Fable 5 @ workspace:8/surface:22"]
        A[Pick next lever from data:<br/>PostHog / GSC / audits / ledger] --> B[Write plan folder<br/>.ay/plans/NAME/PLAN.md]
        B --> C[git commit the plan]
        C --> D[Dispatch prompt via cmux CLI]
        M[Harvest: read RESULT / REVIEW md] --> N[Paste ledger entry<br/>FIX-NNN + baseline + check-by]
        N --> O[git commit artifacts<br/>+ IndexNow if posts changed]
        O --> A
    end

    subgraph DISPATCH["Dispatch mechanics"]
        D --> D1["cmux select-workspace workspace:N<br/>(reattach hidden surface)"]
        D1 --> D2["cmux send --workspace N --surface S<br/>'Next task: read .ay/plans/NAME/PLAN.md...'"]
        D2 --> D3["cmux send-key enter"]
        D3 --> D4["VERIFY delivery: grep the worker's<br/>~/.claude transcript for the plan name"]
        D4 -- not delivered --> D2
    end

    subgraph WORKER["WORKER -- Sonnet 4.6, bypass permissions, own cmux pane"]
        W1[Read PLAN.md] --> W2[Execute: DB edits / code / audit<br/>backups first, zero em dashes]
        W2 --> W3[Write RESULT.md or AUDIT.md<br/>into the SAME plan folder]
        W3 --> W4["CALLBACK (last action):<br/>cmux send --workspace workspace:8<br/>--surface surface:22<br/>'WORKER-DONE plan: one-line status'<br/>+ send-key enter"]
    end

    D4 -- delivered --> W1
    W4 -- "wakes the orchestrator<br/>as a user message" --> M
```

## 2. The callback trick (the innovative part)

The orchestrator never polls. Each worker prompt ends with an instruction to re-prompt the
orchestrator's own Claude Code session through cmux when finished. The worker literally types
into the orchestrator's terminal.

```mermaid
sequenceDiagram
    participant O as Orchestrator (ws8/s22)
    participant C as cmux socket
    participant W as Worker (wsN/sS)

    O->>C: send "Next task: read .ay/plans/X/PLAN.md ... + callback"
    C->>W: text lands in worker's input box
    O->>C: send-key enter
    C->>W: prompt submits, worker starts
    Note over O: orchestrator ends its turn.<br/>No polling. No watcher loop.
    W->>W: executes plan, writes RESULT.md
    W->>C: send "WORKER-DONE X: status" to ws8/s22
    W->>C: send-key enter
    C->>O: message arrives as a USER PROMPT<br/>orchestrator wakes instantly
    O->>O: harvest RESULT.md, update ledger, commit
    O->>C: dispatch next task to the now-idle worker
```

The callback text is one line: plan name + status. The real payload always lives in the
plan folder's markdown files; the callback is only a wake-up signal.

## 3. The review layer (nothing ships unreviewed)

```mermaid
flowchart LR
    F[Fixer worker<br/>applies change<br/>+ RESULT.md] --> R[DIFFERENT worker reviews<br/>adversarially: facts vs sources,<br/>backups vs DB, honesty, dashes,<br/>build green]
    R --> V{Verdict in REVIEW.md}
    V -- CLEAN --> L[Orchestrator logs ledger entry<br/>with baseline + check-by date]
    V -- NEEDS FIXES --> F2[Fix cycle dispatched<br/>often to a third worker]
    F2 --> R2[Re-verify] --> L
```

Rule: a worker never reviews its own work. Reviews caught, among others: meta fields silently
never written to the DB, a 43% fabrication rate in generated excerpts, fake case study cards,
and a booking button pointing at the wrong calendar URL.

## 4. Failure handling

```mermaid
flowchart TD
    S[Send appears OK] --> V{Transcript grep:<br/>did the prompt land?}
    V -- yes --> OK[Worker busy per<br/>~/.claude sessions registry]
    V -- no --> D{Diagnose via read-screen}
    D -- "context full<br/>(0% until auto-compact)" --> R1["/exit, relaunch<br/>claude --model sonnet<br/>--dangerously-skip-permissions,<br/>resend task"]
    D -- "worker died silently<br/>(API error, no output)" --> R2[Reassign plan to another worker<br/>+ tell dead worker: do NOT resume]
    D -- "surface IDs remapped<br/>(cmux restart)" --> R3[cmux tree to remap,<br/>interrupt misrouted agents with escape,<br/>redispatch to correct surfaces]
    D -- "ghost suggestion /<br/>message queued" --> R4[escape, resend text yourself,<br/>never press enter on text you did not send]
```

Ground truth is never the screen: the sessions registry (`live-sessions.sh`) and the workers'
`~/.claude/projects/<encoded-cwd>/*.jsonl` transcripts decide who is busy, who died, and what
was delivered.

## 5. The file contract

```mermaid
flowchart LR
    subgraph PLAN[".ay/plans/NAME/"]
        P1[PLAN.md<br/>task spec, gates, rules]
        P2[backups: pre-edit copies<br/>of every touched post/file]
        P3[RESULT.md / AUDIT.md / REVIEW.md<br/>worker outputs]
    end
    subgraph TRACK[".ay/tracking/"]
        T1[ASSUMPTIONS-LEDGER.md<br/>every change = a bet:<br/>baseline + check-by date + status]
        T2[PENDING.md / HANDOFFS.md<br/>owner decisions + session handoffs]
    end
    subgraph PROTO[".ay/plans/"]
        R0[WORKER-PROTOCOL.md<br/>standing rules incl. the callback]
        R1[CRO-DATA.md / MEASUREMENT.md<br/>shared data snapshots]
    end
    P3 --> T1
    P1 -.references.-> R0
```

## Key rules that make it work

1. One plan folder per task; the prompt only says "read PLAN.md and execute it exactly" plus the callback footer. Prompts stay short; specs live in git.
2. Workers are Sonnet with `--dangerously-skip-permissions`; the orchestrator is the only expensive model and only plans, verifies, and integrates.
3. Every worker prompt ends with the callback: `cmux send --workspace workspace:8 --surface surface:22 "WORKER-DONE <plan>: <status>"` then `cmux send-key ... enter`. Blocked workers send `WORKER-BLOCKED` instead.
4. Verify every dispatch by grepping the worker's transcript for the plan name; cmux sends can time out yet deliver, or "succeed" into the wrong pane after a restart renumbers surfaces.
5. Shared working tree: no worker ever switches branches; all commits ride the current branch and a single PR the human merges.
6. Every non-trivial change gets a ledger entry with a measured baseline and a check-by date, so a future session verifies whether the bet paid off.
