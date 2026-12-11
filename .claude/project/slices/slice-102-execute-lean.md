# Slice 102 — execute-lean

> Completed: 2026-12-11
> Commits: ba8fbca..cdbef57 (direct on main) · epic: [epic-008 — Lean commands](./epic-008-lean-commands.md)

## What

`commands/execute.md` shrinks from 119 KB to 55 KB; a run reads about 72–93 KB in all, depending on its path
(in-place ≈ 17 KB of sections, sequential ≈ 29 KB, parallel worktree ≈ 38 KB). The pre-assertions, the three paths
(parallel worktree, in-place, sequential epic), the post-assertions, the output formats and the error handling are read
from `references/execute.md` (45 sections) through `scripts/reference-section.sh`, each right before it runs. The run
behaves as before.

## Why

- At 119 KB execute was the largest command, and a run needs one of its paths. Step 1b, the mode branch, stays in the
  router because it decides which sections are read; the autopilot path stays there for now — its own epic entry
  (execute-autopilot-lean) moves it.
- The harnesses read router and reference one after the other, so they check the text the agent reads.
- Walk-through: every run reads `pre-a1` … `pre-a7` and `step-1` (the lock). Then: worktree `step-1c` … `step-10`;
  in-place `in-place`, `i1` … `i3`; sequential `step-1c`, `sequential`, `s0` … `s5`; `--autopilot` the router's
  autopilot section, which borrows `s0` … `s5`. Then the matching `p1` … `p7` and output sections, `error-handling` on a
  failure. The Phase-5 probe showed the reading up to the slice branch (see Decisions); verify-run round 1 passed all 20
  checks.

## Decisions

- **Step 1b (Branch on mode) stays in the router** — it decides which path, and so which sections, a run reads; it is
  execute's Mode Detection (slice-101's rule).
- **The autopilot path stays in the router for this slice** — its own epic entry (execute-autopilot-lean) moves it;
  `ROUTER_MAX` execute (56000) is interim until then. Promoted to `rules.md` (Stack & Tools, the reference harness).
- **The pattern of slices 100–101 otherwise unchanged** — router + reference read together by the harnesses, `####`
  continuation headings, the map in both directions, every section ≤ 3,900 bytes, a headless probe in Phase 5.
- **Phase-5 probe** (`claude -p "/craft:execute slice-001 (headless probe …)" --plugin-dir <repo> --permission-mode
  acceptEdits --allowedTools "Skill(craft:prime)" "Skill(craft:build)" "Bash(bash test.sh)"`, a scratch project with
  `Execution → Mode: in-place` and one planned slice): the transcript shows the agent reading `pre-a1` … `pre-a7` and
  `step-1`, then `in-place`, `i1` … `i3`, `p4`, `p5` and `output-format` through the reader; it passed A1–A7, took the
  lock and created the slice branch. Unshown: the in-place build and the halt — headless mode refused the plan's
  `Status:` write under `.claude/` as a sensitive file (as in slice-101); the agent removed the empty branch and released
  the lock. The parallel, sequential and autopilot paths are unshown by a probe; the harnesses cover them.
- Review round 1 (1 Heavy, 6 Light, all fixed in-phase) caught the map listing `step-9` (the review checkpoint) after
  `step-6-merge`: an agent reading in map order would have merged a slice into the epic branch before the checkpoint.
  Round 2 (5 Light, all fixed in-phase) completed the list of sections the autopilot run borrows (`p2`, `p4`,
  `output-stops`), placed `step-10` between `p3` and `p4` by its label, and made `test-plan-gate-state.sh` read router +
  reference.

## Commits

- `ba8fbca` — feat(commands): make /craft:execute a lean router
- `cdbef57` — docs: describe the lean execute command

## How (Diagram)

```mermaid
flowchart LR
  R["commands/execute.md<br/>router · 1b · autopilot"] --> A["pre-a1…a7 · step-1"]
  A --> B{"step 1b"}
  B -->|worktree| W["step-1c … step-10"]
  B -->|in-place| I["in-place · i1–i3"]
  B -->|sequential| S["step-1c · sequential · s0–s5"]
  B -->|--autopilot| AP["autopilot (router)"] -.-> S
  W & I & S --> P["p1–p7 · output-*"]
  W & I & S & P -.->|reference-section.sh| X["references/execute.md<br/>45 sections ≤ 3,900 B"]
```
