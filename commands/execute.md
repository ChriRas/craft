---
description: Autonomously execute an epic or single slice. Parallel worktree mode (default) creates parallel git worktrees and delegates Phase 4–7 to subagents per slice, merging into an epic-branch; in-place mode builds a single slice on a branch in the main checkout, halts before Phase 5 for IDE review (resumed via /craft:release); sequential epic mode runs an epic's slices one-by-one in place, landing each per slice — committed directly on the trunk (direct) or via an approved PR (pull-request/protected-main) — with a review halt between; `--autopilot` runs an epic's slices one-by-one in place on its epic branch with foreground slice-builders and no halt between them — planning unplanned entries with slice-planner agents behind one plan gate first — stopping only where a human is needed and asking at the end whether to merge into main.
argument-hint: "<epic-NNN [--autopilot] | slice-NNN>"
allowed-tools: ["Bash", "Read", "Write", "Edit", "Glob", "Grep", "Task"]
---

# /craft:execute — Autonomous Build Orchestrator

## Purpose

Turn a planned epic (or a single planned slice) into shipped code without per-phase user intervention. Spawns one git worktree per runnable slice, runs Phases 4–7 inside each via the `slice-builder` subagent, merges slice-branches into a dedicated epic-branch as they complete, and stops for human review only at epic-end (or after each slice if the epic's `## Review Checkpoints` opts in).

This command is a **durable-state mutation** (creates worktrees, branches, merge commits; updates slice/epic plans) and follows the Pre/Post-Assertion pattern documented in `skills/workflow/SKILL.md`.

For a single slice without an epic, the orchestrator runs the same loop with one worktree; the final merge target is `main` rather than an epic-branch.

---

## Pre-flight

> **Ensure-primed gate** — before the checks below, if the session marker `.claude/plans/.primed` is absent, emit *"Session not primed — running /craft:prime first"*, run `/craft:prime` (it loads project context, verifies the required tools, and writes the marker), then resume this command. Silent no-op when the marker is already present. Defined in `skills/workflow/SKILL.md` → **Session Priming Gate**.

### Step 1 — Hold project knowledge

- `Read` `.claude/project/intent.md` and `.claude/project/rules.md`. Hold both in context.
- `Read` the project's `## Worktree Settings` section in `rules.md`, if present. Note any overrides for `Worktree path pattern` or `Branch name pattern`; otherwise use defaults (`../<repo>-worktrees/<slice-id>-<slug>/` and `<slice-id>-<slug>`).
- `Read` `.claude/project/craft-profile.md`, if present. Note `Execution → Mode` (`worktree` | `in-place`), `Commit Policy → Auto-commit` (`on` | `off`), and `Epic Mode → Default` (`parallel` | `sequential`). When the profile or a field is absent, apply the documented defaults — `Mode: worktree`, `Auto-commit: on`, `Epic Mode: parallel` (see `craft-profile-defaults.md`). In Procedure step 1b, `Execution → Mode` selects the path for a **single-slice** target and `Epic Mode` for an **epic** target.

### Step 2 — Resolve target

The argument is `epic-NNN` or `slice-NNN`. If absent, abort: *"`/craft:execute` requires a target (`epic-NNN` or `slice-NNN`). Run `/craft:epic` or `/craft:plan` first, then call `/craft:execute <target>`."*

A second argument `--autopilot` selects the **Autopilot run** (step 1b; its sections are listed under `## Sections`) and is valid on an epic target only. On a
slice target, abort: *"`--autopilot` runs an epic. Run the slice with `/craft:execute <slice-NNN>`, or list it in an
epic."* It is chosen per run, never read from the profile: an autopilot run is one the human starts on purpose (D32).

---

## Pre-Assertions

Run A1–A7 (`pre-a1` … `pre-a7`). Any failure stops the command before any worktree is created.

---

## Procedure (Autonomy Level 2 inside plan scope, Level 0 for the final commit)

Step 1 (`step-1`, the lock) runs first, on every path; then:

### 1b. Branch on mode

Pick the path from the target kind and the profile:

- **Single-slice target** — branch on `Execution → Mode` (default `worktree`):
  - **`worktree`** (default) — continue with steps 1c–10 (`step-1c` … `step-10`): the parallel, worktree-isolated path. Its work is committed per sub-task inside the worktree — by step 6, once the slice clears review; the build itself never commits — because its merge model depends on commits on the slice branch (epic Decision C), so `Auto-commit: off` is ignored here.
  - **`in-place`** — skip steps 1c–10 entirely and follow the **In-place path** sub-procedure (`in-place`, `i1` … `i3`). It builds the single slice on a branch in the main checkout, makes no commits, and halts before Phase 5 for human IDE review.
- **Epic target with `--autopilot`** — follow the **Autopilot run** (`autopilot`, `a0` … `a5-answer`, where `## Sections`
  places them), whatever `Epic Mode` says: its a0 has already settled the epic branch (before A6), so step 1c runs with
  that branch as the trunk; then skip steps 2–10 and follow the Sequential epic path with the autopilot deltas.
- **Epic target** — branch on `Epic Mode` (default `parallel`):
  - **`parallel`** (default) — continue with steps 1c–10 (`step-1c` … `step-10`): the worktree fan-out + epic-branch merge.
  - **`sequential`** — run step 1c, then skip steps 2–10 and follow the **Sequential epic path** sub-procedure (`sequential`, `s0` … `s5`). It runs the epic's slices **one-by-one in dependency order**, each built in the main checkout and landed per slice (committed on the trunk under `direct`, or via an approved PR under `pull-request` + `Protected-main: yes`), halting for review between slices. (`Execution → Mode` governs single-slice targets only; it does not apply to epic targets — an epic runs in place via `Epic Mode: sequential`, per A7.)

---

## Post-Assertions

Run P1–P7 (`p1` … `p7`) after the procedure completes. P1 and P3 apply to the parallel worktree path only; P5 to the in-place path; P6 to the sequential epic path; P7 to an autopilot run. Any failure → warn loudly. No auto-rollback.

---

## Sections

The assertions, the parallel worktree path (steps 1–10), the in-place path, the sequential epic path, the autopilot
run, the post-assertions and the output formats live in `references/execute.md`, one anchored section each. Read the ones your
path runs (step 1b), in this order, each whole right before you run it, and follow it:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/reference-section.sh" "${CLAUDE_PLUGIN_ROOT}/references/execute.md" <anchor>
```

In CRAFT's own repo, with the plugin root unresolved, `<project-root>/` for both. A plugin-root placeholder inside a
section is not filled in: use `${CLAUDE_PLUGIN_ROOT}`. `ERROR=` → `grep -n 'craft:anchor <anchor>'` in that file, then
`Read` offset / limit through the section's heading to the next heading or anchor. An autopilot run reads its own
sections where this list places them — the run-wide rules after `pre-a4`, `ap` after the lock, and `a1` … `a5-answer`
before `s1`, because they change `s1` … `s5` and must be in hand before any of them is acted on — and borrows
`step-1c`, `sequential`, `s0` … `s5`, `step-5` / `step-5-spawn`, `step-6` … `step-6-merge`, `step-8`, `p2`, `p4`, `p7`,
`output-autopilot`, `output-stops` and `error-handling` / `error-handling-more` — read each where its text names the step.

- `pre-a1` — onboarded
- `pre-a2` — target plan exists
- `pre-a3` — working tree clean
- `pre-a4` — no concurrent run
- `autopilot` — the autopilot run: what differs (autopilot only, from here)
- `a0` — preconditions and the epic branch (autopilot: after `pre-a4`, before `pre-a6` and the lock)
- `autopilot-log` — every log line through the helper (autopilot)
- `master-files` — the master's own files (autopilot)
- `who-decides` — who decides what (autopilot)
- `budget-guard` — the budget guard (autopilot: a2, a3, a4, a4-epic-check)
- `cache-guard` — the cache guard: arm at every human stop (autopilot)
- `cache-guard-disarm` — disarm, the restart, a guard that cannot arm (autopilot)
- `pre-a5` — manifest readable
- `pre-a6` — DAG resolvable
- `pre-a7` — epic mode
- `step-1` — take the lock (every path, first)
- `ap` — plan the unplanned entries (autopilot: after the lock, before `step-1c`)
- `ap-plan` — allocate, spawn the planners, link (autopilot)
- `ap-check` — check the package (autopilot)
- `ap-gate` — the plan gate (autopilot)
- `step-1c` — read what an earlier run left
- `step-2` — trust the worktree base (parallel)
- `step-3` — the epic worktree
- `step-4` — the runnable frontier
- `step-5` — spawn slice-builders
- `step-5-spawn` — before spawning: the model
- `step-6` — collect outcomes
- `step-6-success` — each success: commit, read back
- `step-9` — review checkpoint: read it before each merge `step-6-merge` makes
- `step-6-merge` — merge, then loop
- `step-7` — surface handoffs
- `step-8` — epic- or slice-ready
- `step-10` — release the lock: after `p1`–`p3`, before `p4`
- `in-place` — the in-place path
- `i1` — slice branch
- `i2` — Phase 4 in place
- `i3` — halt before Phase 5
- `sequential` — the sequential epic path (and the autopilot run's base)
- `s0` — resume a mid-landing slice
- `a1` — run-start briefing (autopilot: read `a1` … `a5-answer` before `s1` — they change `s1` … `s5`)
- `a2` — build with a foreground builder (autopilot: changes s2's delegation)
- `a2-outcome` — classify the outcome (autopilot)
- `a3` — land on the epic branch at Level 2 (autopilot: changes s3)
- `a3-visual` — the visual lock and the epic's pages (autopilot: a3's step 2)
- `a4` — no halt between slices (autopilot: changes s4, and s1's stop on a held slice)
- `a4-epic-check` — the epic check before a5 (autopilot: when s1 sends the run to a5)
- `a5` — epic end: the digest and the sign-off (autopilot: replaces s5)
- `a5-acceptance` — demo (also in the human's Chrome), click list or skip, before the merge question (autopilot: an epic with pages)
- `demo-drive` — how a demo is driven (autopilot: a5-acceptance's `[D]`; `/craft:test` 5a reads it too)
- `demo-drive-chrome` — the demo in the human's own Chrome, when connected (a5-acceptance's `[M]`, `/craft:test` 5a)
- `a5-answer` — the answers (autopilot)
- `s1` — order and tie-break
- `s2` — build one slice
- `s3` — land it
- `s4` — halt between slices
- `s5` — epic complete
- `p1` — worktrees exist
- `p2` — plan statuses
- `p3` — epic-branch merges
- `p4` — lock released
- `p5` — in-place halt
- `p6` — sequential landing
- `p7` — autopilot end
- `output-format` — output: epic, lone slice, in-place
- `output-sequential` — output: sequential epic
- `output-autopilot` — output: autopilot
- `output-stops` — output: aborted, review checkpoint
- `error-handling` — when a step fails
- `error-handling-more` — interrupts and `/craft:pause`, P1–P4 failures, autopilot stops

---

## What This Command Does NOT Do

- It does **not** plan — outside an autopilot run. Run `/craft:plan` (slice) or `/craft:epic` (epic) first. (An autopilot run plans an epic's unplanned entries in **ap**, behind the plan gate.)
- It does **not** merge the epic-branch (or lone-slice-branch) into `main`. `/craft:commit` does that, after user review. The one exception is an autopilot run's a5, and only on the human's `[Y]`.
- In an **autopilot run** it does **not** remove a human stop, run the phase commands in the master, judge a plan's content (the planners and the human at the gate do — *Who decides what*, `who-decides`), build anything the plan gate has not approved, write `intent.md` / `rules.md`, push anything but the epic branch on a5's `[Y]` under protected main, or close the epic plan.
- It does **not** clean up worktrees. `/craft:archive` (Phase 9) does that after the user has confirmed merge-to-main.
- It does **not** auto-resolve Heavy + needs-rethinking findings. Those escalate to the user via Handoff.
- It does **not** modify `intent.md` or `rules.md`. Architectural decisions surfaced inside a slice live in that slice's `## Decisions Made During This Slice` for Phase 9 promotion.
- It does **not** push to remote. No `git push` happens here — that is a separate user step.
- In **in-place** mode (single-slice) it does **not** create a worktree, does **not** auto-commit, and does **not** run past Phase 4 — it halts before Phase 5 and hands off to `/craft:release`. An **epic** target follows its `Epic Mode` regardless of `Execution → Mode` (A7), running in place via `Epic Mode: sequential`.
- In **sequential epic** mode (`Epic Mode: sequential`) it does **not** create worktrees or an epic-branch, and does **not** run slices in parallel — it lands the epic's slices one-by-one in place and halts for review between slices (resume by re-running `/craft:execute <epic>`). Each slice lands per the Merge Workflow: committed directly on the trunk (`direct`), or via its own approved PR that the human merges through the "Freigabe ≠ Merge" gate (`pull-request` + `Protected-main: yes`), with the local trunk synced after each merge.
