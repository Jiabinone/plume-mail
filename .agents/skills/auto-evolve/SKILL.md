---
name: auto-evolve
description: >-
  Launch Plume Mail's zero-idle, open-exploration continuous evolution loop via `run_workflow` with 3 streaming slots, per-round chat reports, and graceful stop-to-clean closing. Use when the user invokes `/auto-evolve` or asks to start continuous/infinite evolution on Plume Mail.
---

# Plume Mail Zero-Idle Continuous Evolution (`/auto-evolve`)

Runs an open-ended, 3-slot streaming evolution loop on an isolated `auto-evolve/YYYYMMDD` branch using [auto_evolve_workflow.py](./scripts/auto_evolve_workflow.py). Every 3 delivered tickets emits a round report; stopping drains in-flight workers and runs full-repo closing cleanup + Release gate.

## Step 1: Prepare Branch, Ledger, & Scratch State

Run in the repo root (all checks must succeed before launching):

1. Remove stale stop signal: `rm -f /tmp/plume-evolve.stop`.
2. Verify `main` is clean (`git status --porcelain` is empty); never modify `main` directly.
3. Let `TODAY=$(date +%Y%m%d)` and `BRANCH="auto-evolve/$TODAY"`. Checkout `$BRANCH` if it already exists for a resume, else `git checkout -b "$BRANCH"` from `main`.
4. If `docs/evolution-ledger.md` still records a previous cycle already merged into `main`, archive it with `git mv docs/evolution-ledger.md "docs/evolution-ledger-${TODAY}-prev.md"`, write a fresh `docs/evolution-ledger.md` containing an empty `<!-- LEDGER_STATE_START ... LEDGER_STATE_END -->` JSON block (`branch`, `base_branch: "main"`, `started_at`, `last_completed_round: 0`, and empty `delivered`, `blacklist`, `ui_qa_deferred`, `closing_cleanup_queue`, `rounds`, `pending_round_items`, `recent_ui_tickets` arrays plus `cleanup_batches_done: 0`, `ui_since_last_qa: 0`), and commit it on `$BRANCH`.
5. Let `SCRATCH="<appDataDir>/brain/<conversation-id>/scratch"`. Run:
   ```bash
   mkdir -p "$SCRATCH/bundles" "$SCRATCH/qa_shots" && \
   rm -f "$SCRATCH/progress_feed.jsonl" "$SCRATCH/latest_round_report.md" && \
   printf "0\n" > "$SCRATCH/reported_round.txt"
   ```

**Done when**: HEAD is on `auto-evolve/YYYYMMDD` with a clean working tree, fresh ledger committed, and `reported_round.txt` initialized to `0`.

## Step 2: Launch Workflow & Periodic Reporter (Same Turn)

Call BOTH tools in parallel in a single turn:

1. **`run_workflow`**:
   - `ScriptPath`: `<repo_root>/.agents/skills/auto-evolve/scripts/auto_evolve_workflow.py`
   - `Description`: `"Plume Mail 零空等无限持续进化"`
   - `WaitMsBeforeAsync`: `0`
   - `Args`:
     ```json
     {
       "scratch_dir": "<SCRATCH>",
       "branch": "auto-evolve/YYYYMMDD",
       "focus_hint": "<optional user focus extracted from prompt, or empty string>"
     }
     ```
2. **`schedule`**:
   - `CronExpression`: `"*/10 * * * *"`
   - `Prompt`: instruct each tick (without disturbing the background workflow) to:
     1. Call `manage_task(Action="list")` to check if the `run_workflow` task is still running and identify its own cron TaskId.
     2. Read `<SCRATCH>/progress_feed.jsonl` and `<SCRATCH>/reported_round.txt`.
     3. For any un-reported rounds (`round > reported_round`): post a concise Chinese round summary (ID/title/commit/duration/incremental gate, visual QA, cumulative counts, active slots) and update `reported_round.txt`.
     4. When a `kind == "final"` entry appears OR the `run_workflow` task has exited: post the final summary from `<SCRATCH>/latest_round_report.md`, update `reported_round.txt`, and call `manage_task(Action="kill", TaskId=<cron_task_id>)`.
     5. If no new round yet and the workflow is still running: read `<SCRATCH>/ledger_state.json` and reply with 1 concise Chinese sentence synchronizing current in-flight slots and backlog.

**Done when**: Both `run_workflow` and `schedule` return active background task IDs, and you confirm branch, script, and stop instructions to the user.

## Step 3: Graceful Stop & Closing Contract

- **User says "停" / "收官"**: immediately execute `touch /tmp/plume-evolve.stop` (leave the `run_workflow` task running so in-flight workers drain cleanly and the 4-step full-repo closing cleanup + Release gate executes automatically). Confirm draining has started.
- **User explicitly says "立刻强停"**: kill both the `run_workflow` task and the cron reporter via `manage_task(Action="kill")`.

## Invariants

- Never run `git push`, never force-push, never modify `main`, and never pause to ask confirmation questions during evolution.
- Follow all `AGENTS.md` redlines (zero 3rd-party Swift deps, Rust `#![forbid(unsafe_code)]`, file-line limits `scripts/check-file-lines.sh`, Zero-Hijack UI QA).
- Evolution builds serialize across worktrees via `scripts/with-build-lock.sh` (`PLUME_BG_QOS=1` using `nice -n 10` + shared warm `CARGO_TARGET_DIR` + auto `sccache`, with no CPU core caps and process-group teardown); isolated workers run targeted tests only and leave full incremental gates and `.app` builds to the warm main workspace.
