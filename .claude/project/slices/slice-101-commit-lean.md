# Slice 101 — commit-lean

> Completed: 2026-12-10
> Commits: 97cab88..9b751df (direct on main) · epic: [epic-008 — Lean commands](./epic-008-lean-commands.md)

## What

`/craft:commit` loads about 14 KB per run instead of 85 KB. `commands/commit.md` keeps Pre-flight, the assertions'
order, Mode Detection and the auto flow and lists its 41 sections under `## Sections`; every assertion, step and mode —
A0–A6, Steps 0–7b, P1–P7, Autopilot Mode, Epic-close and its PR path — is read from `references/commit.md` through
`scripts/reference-section.sh` right before it runs. The commit behaves as before.

## Why

- At 85 KB commit was the second-largest command, and a run needs one of its four modes. Mode Detection stays whole in
  the router, because it decides which sections are read.
- The harnesses read router and reference one after the other, so they check the text the agent reads.
- Walk-through: Standard mode reads `a0` … `a6`, `step-0` … `step-5b`, `step-6-land`, `step-7-close`, `step-7b`,
  `p1` … `p7`, `output-format`; the finalize modes `step-1a` / `step-1b` and `step-7-finalize`; protected main
  `step-6-first` / `step-6-second` and `step-7-trunk`; an autopilot epic branch `autopilot-landing` (and in an a3 run
  `autopilot-a3`) before `step-0`; Epic-close `epic-close` to `pr-path-output`, plus the shared steps it names. A
  headless probe showed the agent reading `a0` … `step-5b` through the reader and landing its commit with the `Slice:`
  footer; the archive write and the plan close stayed unshown (headless mode refused writes under `.claude/`; a
  `bypassPermissions` rerun was refused by the session's auto-mode check) and are covered by the harnesses.

## Decisions

- **The router keeps Mode Detection and the assertions' order**; A0–A6 and P1–P7 move — each is a step the run executes.
- **The reference keeps commit.md's order and headings** — a harness scoping a region by heading reads the same region
  in router + reference concatenated.
- **Harnesses read commit.md's text as the router followed by its reference** — one copy step per harness (slice-100's
  pattern). *Why not* the reference alone: a pin on Mode Detection would miss the router.
- **Continuation headings are `####`** — a scope that stops at any heading up to `###` (the status graph's
  Autopilot-Mode check) reads on across a split.
- **Step 0 carries `<!-- craft:choice none -->`** — its `[K]/[I]/[R]/[D]` mention is no question.
- **test-reference-sections' mutation copies hold only the file they change**, the map mutations every `ROUTER_MAX`
  router behind an unmutated control — with 61 anchors a full copy per mutation ran past 10 minutes; now 2:44.
- **test-worktree-kinds' Mode-Detection region ends at `## Post-Assertions`** — run to the end of the text, `grep -q`
  closed the pipe early and pipefail read it as a miss.
- Review round 1 (1 Heavy, 6 Light, all fixed in-phase) caught the map listing `autopilot-a3` after the
  post-assertions: an a3 run would have skipped the Phase-7 carry check — it now stands before `step-0`.

## Commits

- `97cab88` — feat(commands): make /craft:commit a lean router
- `9b751df` — docs: describe the lean commit command

## How (Diagram)

```mermaid
flowchart LR
  R["commands/commit.md<br/>router ≤ 15,000 B"] --> MD{"Mode Detection"}
  MD -->|Standard| S["a0–a6 · step-0…5b<br/>step-6-land · step-7-close · 7b<br/>p1–p7 · output-format"]
  MD -->|finalize| F["step-1a / 1b<br/>step-7-finalize"]
  MD -->|protected main| P["step-6-first / second<br/>step-7-trunk"]
  MD -->|Epic-close| E["epic-close … pr-path-output"]
  MD -->|autopilot branch| A["autopilot-landing · autopilot-a3"]
  S & F & P & E & A -.->|reference-section.sh| X["references/commit.md<br/>41 sections ≤ 3,900 B"]
```
