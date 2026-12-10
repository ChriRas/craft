---
description: Phase 9 — atomic commits, decisions promotion dialog, slice archive write, plan file closing (deleted, or moved into .claude/plans/.closed/ under a rule on removing files). On a pull-request + Protected-main profile it opens a PR and merges via gh only after a GitHub approval ("Freigabe ≠ Merge"). The slice closes here — and a finished epic (Epic-close: after an autopilot run's merge, a sequential run, or slice by slice by hand).
allowed-tools: ["Bash", "Read", "Write", "Edit", "Glob"]
---

# /craft:commit — Phase 9 Commit & Cleanup

## Purpose

Close the slice properly: split changes into atomic commits with Conventional Commits + `Slice:` footers, surface decisions for promotion to `intent.md` / `rules.md`, write the slice archive entry from the Phase 6 recap, and close the ephemeral plan file (deleted, or moved into `.claude/plans/.closed/` — Step 7).

This command is a **durable-state mutation** (git history, project knowledge files, slice archive, plan closing) and follows the Pre/Post-Assertion pattern documented in `skills/workflow/SKILL.md`. Follow that skill for Phase 9 mechanics.

---

## Pre-flight

> **Ensure-primed gate** — before the checks below, if the session marker `.claude/plans/.primed` is absent, emit *"Session not primed — running /craft:prime first"*, run `/craft:prime` (it loads project context, verifies the required tools, and writes the marker), then resume this command. Silent no-op when the marker is already present. Defined in `skills/workflow/SKILL.md` → **Session Priming Gate**.

### Step 1 — Locate active slice

<!-- craft:reads status=committing -->
- `Glob` `.claude/plans/*.md`. Identify the slice expected to be in `Status: committing` (or `awaiting-approval`, completing a protected-main PR). Pre-Assertion A2 below aborts on anything else.

This step is informational. The Pre-Assertions enforce that a single, valid slice plan is present.

### Step 2 — Hold the recap draft

If a slice plan is found, read its `## Recap Draft` section (written in Phase 6). It will feed the slice archive entry. Empty/missing recap is caught by the Pre-Assertions.

---

## Pre-Assertions

Run A0–A6 (`a0` … `a6`). Any failure stops the command before any commit, archive write, or deletion happens.

**The order.** First Mode Detection's *Which worktrees count* and step 0 (below): when step 0 finds the **Epic-close**
mode, A1–A6 do not run — that mode has its own pre-assertions (`epic-close-checks`, `epic-close-e3`). Then A0, then Mode Detection steps 1–2
(A0 guards them: they need the main checkout), then A1–A6 — A3 and A6 read the mode steps 1–2 detected.

---

## Mode Detection

`/craft:commit` runs in one of four modes. Run this detection **before Step 1** and pick the matching procedure path. Run it from the **main checkout**, not from inside a worktree.

- **Standard mode** — changes are uncommitted on the **current branch**: usually `main` with no `/craft:execute` run, but also a `<slice-id>-<slug>` branch when a slice was built in-place on a branch in the main checkout (an in-place single slice, or a sequential-epic slice under `pull-request` + `Protected-main: yes` — A6 needs that branch to open the PR from). Follow Steps 1–7 exactly as written below — except on an autopilot epic branch `epic-<NNN>-<slug>` in the main checkout, where the **Autopilot Mode** differences (`autopilot-landing`, `autopilot-a3`) apply from Step 1 on.
- **Slice-finalize mode** — `/craft:execute <slice-NNN>` has completed; a worktree at `../<repo>-worktrees/<slice-id>-<slug>/` holds the slice-branch with `Status: committing` (first pass) or `awaiting-approval` (protected-main PR completion, second pass) and a clean tree. Follow Steps 1a, 2, 4, 5, 5b, 6, 7 (with the merge in Step 1a replacing Step 1's atomic split — the orchestrator already committed the sub-task work inside the worktree).
- **Epic-finalize mode** — `/craft:execute <epic-NNN>` has completed; an `epic-<NNN>-<slug>` worktree exists with every contained slice already merged in. Follow Steps 1b, 2, 4, 5, 5b, 6, 7. The decisions walk in Step 4 runs once per included slice.
- **Epic-close mode** — a finished epic with no epic worktree: an autopilot run's a5 `[Y]` merged its epic branch into
  the trunk (`direct`) or opened a PR for it (`pull-request` + `Protected-main: yes`), or a sequential / hand-worked epic
  has every slice landed. Every slice already closed, and what is left is the epic itself (D37, D38). Under protected
  main it runs in **two passes**, like Epic-finalize (D39). Follow the **Epic-close Mode** sections (`epic-close` to `pr-path-output`) —
  its own pre-assertions, steps and post-assertions. Step 0 below judges it first, so on an autopilot epic branch with no
  slice at `committing` it wins over Standard mode's Autopilot differences.

**Which worktrees count** (slice-078). Steps 0, 1 and 2 below judge the linked worktrees only through
`scripts/worktree-kinds.sh` — which worktree is CRAFT's (a branch carrying a `slice-<NNN>` or `epic-<NNN>` token) is
defined in its header, once. Run it once, from the project root, before step 0:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/worktree-kinds.sh"
```

A worktree on no slice or epic branch — detached, or on another branch — decides no mode and no guard. Name each
`KIND=foreign` line in one line of the output, its fields as printed, and go on:

```
· Worktree <WORKTREE> (<BRANCH>) is on no slice or epic branch — ignored
```

The helper cannot run (non-zero exit, no `CRAFT_COUNT=`) → say so in one line and stop before any write: without its
answer the mode cannot be judged.

**The start branch** (slice-080). Before step 0, hold `git branch --show-current` as `<start-branch>` — the branch this
run started on (empty on a detached HEAD). Step 7's *In-place-finalize* reads it: by then *Plans and the trunk under
protected main* may already have moved the checkout to the trunk.

Detection logic:

0. **A finished epic.** Only when no *slice* plan under `.claude/plans/` is at `Status: committing` or
   `awaiting-approval`, `worktree-kinds.sh` reports `CRAFT_COUNT=0`, and `git branch --show-current` is
   the trunk (`main`, or the trunk `rules.md` `## Deployment` names) — or, on the PR path, an autopilot epic branch
   `epic-<NNN>-<slug>` (the one a5's PR leaves checked out) or a close branch `epic-<NNN>-<slug>-close` (Epic-close's own
   first pass): run, from the project root,

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/epic-close-state.sh" --trunk <trunk>
   ```

   Mode = Epic-close when any of these holds: a line reads `STATE=closing` (an epic plan at `awaiting-approval` whose
   close PR is open — the **second pass**, run from the three branches above: the first pass leaves the checkout on the epic
   branch or the close branch, and the trunk is where the human may have gone since), `CLOSABLE_COUNT=` is above 0, or a line reads
   `STATE=pr-path` with `BRANCH=` equal to the current branch (the epic's PR is open and this checkout is its branch —
   the **first pass**, riding on that PR). None holds, at least one epic line, and **no slice plan** under
   `.claude/plans/` (only epic plans) → **stop here**, before A1: there is no slice to commit either, and A1/A2
   would answer with a slice message — A1 takes the lone epic plan for the slice and A2 rejects it as not reviewed
   (slice-061 review R1-1). Print *"Phase 9 aborted — no slice at `committing` and no epic to close:"*, then one line per
   epic plan as that mode's state table words it. Nothing was written. A slice plan exists (at another status), or no
   epic plan → go on with step 1: A1/A2's slice message is the one that helps then. The helper cannot run (non-zero
   exit) → say so in one line and go on with step 1.
1. `worktree-kinds.sh` reports `CRAFT_COUNT=0` → mode = Standard.
2. Otherwise, for each `KIND=craft` worktree, look up the matching plan file under `.claude/plans/`.
   - Branch starts with `epic-` and the epic plan exists with all decomposition entries archived/merged → Epic-finalize mode (the matching epic-worktree is the merge source).
   - Branch matches `slice-<NNN>-<slug>` and the slice plan has `Status: committing` **or** `awaiting-approval` (protected-main PR completion) → Slice-finalize mode.
   - Anything else — a slice still building, a worktree an aborted slice left, a branch with no plan — is no finalize
     target. Name it in one line, `<STATUS>` being its plan's `Status:` or `none` when no plan matches, and go on:

     ```
     · Worktree <WORKTREE> (<BRANCH>, plan <STATUS>) is no finalize target — not finalized by this run
     ```

   No worktree matched a finalize mode → mode = Standard (A6 then judges a trunk commit under protected main). If multiple plausible modes match, ask the user which one to finalize (defensive — should not happen in normal flow; <!-- craft:choice --> ask it with `AskUserQuestion`, one option per plausible mode — where the tool is not available, as text).

When the protected-main PR gate has opened a PR (Step 6, first pass), the finalize target's
plan carries `Status: awaiting-approval`: the slice plan for lone-slice / Slice-finalize, or
the epic plan for Epic-finalize (that plan is the Epic-finalize target for the second pass) and for Epic-close's PR path
(step 0's `STATE=closing`: the second pass is found by the helper, not by a worktree — Epic-close Mode, *The PR path*).

If the user invokes `/craft:commit` from inside a worktree, refuse: *"Run `/craft:commit` from the main checkout, not from inside a worktree. `cd` to `<main-path>` first."*

---

## Post-Assertions

Run P1–P7 (`p1` … `p7`). Any failure → warn loudly, surface to the user, do **not** pretend success. No auto-rollback (git history is durable). On the protected-main PR **first** invocation (Step 6 halts at `awaiting-approval` before Step 7), only P1–P4 apply; P5–P6 run on the second invocation after `gh pr merge`.

---

## Sections

The rest lives in `references/commit.md`, one anchored section each, at Autonomy Level 1 (an a3 run: Level 2). Read
each whole, right before you run it, and follow it:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/reference-section.sh" "${CLAUDE_PLUGIN_ROOT}/references/commit.md" <anchor>
```

In CRAFT's own repo, with the plugin root unresolved, `<project-root>/` for both. A plugin-root placeholder inside a
section is not filled in: use `${CLAUDE_PLUGIN_ROOT}`. `ERROR=` → `grep -n 'craft:anchor <anchor>'` in that file, then
`Read` offset / limit through the section's heading to the next heading or anchor. Read the ones your mode runs, in
this order — Mode Detection names the steps of each mode; `error-handling` when a step stops:

- `a0` — main checkout (Epic-close: E1 runs it; A1–A6 not)
- `a1` — one slice ready
- `a2` — plan frontmatter
- `a3` — working state
- `a4` — tests green
- `a5` — recap present
- `a6` — protected main needs a branch
- `autopilot-landing` — on an autopilot epic branch: its differences, before `step-0`
- `autopilot-a3` — when `/craft:execute` a3 runs this command, before `step-0`
- `step-0` — every mode, first: the protected-main second-pass short-circuit
- `step-1` — the commit split (Standard)
- `step-1a` — slice-branch merge (Slice-finalize)
- `step-1b` — epic-branch merge (Epic-finalize)
- `step-2` — commit messages
- `step-3` — stage and commit (Standard)
- `step-4` — decisions promotion
- `step-5` — the archive entry
- `step-5b` — commit the record
- `step-6-land` — land the branch; then, under protected main,
- `step-6-first` — the first invocation, or
- `step-6-second` — the second
- `step-7-close` — close the plans; also
- `step-7-trunk` — under protected main, or in place on a branch
- `step-7-finalize` — the finalize modes
- `step-7b` — free blocked dependents
- `p1` — commits landed
- `p2` — tree clean
- `p3` — archive exists
- `p4` — promotions written
- `p5` — plans closed
- `p6` — worktrees removed (finalize)
- `p7` — dependents consistent
- `output-format` — the closing output
- `error-handling` — when a step stops or fails
- `epic-close` — Epic-close: kinds, paths, states; it runs the steps it names (`a0`, `step-4`, `step-5b`, …)
- `epic-close-checks` — E1, E2
- `epic-close-e3` — E3
- `epic-close-steps` — E4, E5, the direct path's steps
- `pr-path-first` — the PR path: its branch, the first pass
- `pr-path-second` — the PR path's second pass; the post-assertions (both paths)
- `pr-path-output` — the output (both paths)

---

## Auto Flow (the end of the flow)

<!-- craft:flow -->
`/craft:commit` is where the auto flow ends (`skills/workflow/SKILL.md` → *Auto flow*): it does not ask
`scripts/flow-state.sh` and starts nothing afterwards; the closing output's `Recommended next:` stands. It does settle a
pause request still pending (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/pause-request.sh" consume --project "<project-root>"`, in CRAFT's own source repo `scripts/pause-request.sh`): the flow
ended, and an unread request must not pause the next slice of this session. A missing or failing helper does not matter here.

---

## What This Command Does NOT Do

<!-- craft:choice none -->

- It does **not** force-push, rebase, or amend prior commits.
- It does **not** silently promote decisions. Every promotion to `intent.md` / `rules.md` requires explicit `[I]` / `[R]` from the user and diff confirmation — in an autopilot run every decision stays `[K]` (Autopilot Mode).
- It does **not** commit if tests are red.
- It does **not** open a PR unless the profile asks for it. A `direct` profile never opens a PR; a `pull-request` + `Protected-main: yes` profile opens one automatically as the profile-driven landing (Step 6) — but even then it **never merges without a real GitHub approval** (no `--admin`), and it opens none for a slice on an autopilot epic branch (Autopilot Mode).
- It does **not** delete `_legacy/` files or any project history.
- It does **not** auto-rollback on post-assertion failure. Git history is durable; partial state is surfaced for human reconciliation.
