# Worker Protocol (standing rules for every plan)

1. Read your plan folder's PLAN.md and execute it exactly. No branch switching in the shared tree.
2. Write your outputs (RESULT.md / REVIEW.md / FINDINGS.md) into the plan folder before anything else ends.
3. **Callback (MANDATORY, last action before you stop):** re-prompt the orchestrator so it wakes immediately instead of polling. Run exactly:

```bash
cmux send --workspace workspace:N --surface surface:S "WORKER-DONE <plan-name>: <one-line status, e.g. RESULT.md written, verdict CLEAN>"
sleep 1
cmux send-key --workspace workspace:N --surface surface:S enter
```

   - Replace `<plan-name>` and the status; keep it to one line, no quotes inside the message.
   - If the send errors, retry once after 5 seconds; if it still fails, run `cmux notify --title "WORKER-DONE <plan-name>" --body "orchestrator callback failed"` as fallback.
   - Also send this callback if you are BLOCKED or hit an unrecoverable error: `WORKER-BLOCKED <plan-name>: <why>`.
4. Never modify Claude Code config (settings, hooks, statusline). Never push to main. Commits ride the current branch.
