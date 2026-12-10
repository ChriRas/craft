# Slice 100 — review-lean

> Completed: 2026-12-10
> Commits: 5729773..9024878 (direct on main) · epic: [epic-008 — Lean commands](./epic-008-lean-commands.md)

## What

`/craft:review` loads under 8 KB per run instead of 37.5 KB. `commands/review.md` settles the mode and the round cap,
lists its 15 sections under `## Sections` and reads each step from `references/review.md` through
`scripts/reference-section.sh` right before it runs it. The review behaves as before — it is the first command whose
markers moved into a reference file.

## Why

- A run follows one mode, yet the whole text was loaded — the autopilot breaker and Subagent Mode too, which an
  interactive run never needs. Pre-flight and the round cap stay in the router because they decide which sections a
  run reads at all; Auto Flow and the pause word stay because they hold in every step.
- The markers move with their sentences, so the harnesses keep binding exactly what the agent reads; the map is checked
  in both directions, so no section is orphaned and no map item points at nothing. This is the pattern for commit,
  execute and onboard.
- Walk-through: the router reads `error-handling` and `findings-rubric`, then `step-1-brief` … `step-7-decide` in
  order; `step-8-loop-back` only on a loop-back, `step-9-breaker` only in an autopilot run; with no new round it starts
  at `step-7-gate`. `slice-builder` reads `subagent-mode` first. A headless probe (`claude -p "/craft:review"
  --plugin-dir`, a scratch slice with an untested function) showed the agent reading the steps through the reader,
  fixing the Heavy finding in-phase and not writing `committing` when the plan write was refused.

## Decisions

- **The router keeps Pre-flight 1–4 in full** — the mode and the round cap decide which sections a run reads at all.
- **Auto Flow and the pause-word line stay in the router** — every interactive run ends there, and the pause word holds
  in every step.
- **The section map is a `## Sections` list** (`` - `<anchor>` — <when> ``), checked in both directions by
  test-reference-sections.sh, with the router size pinned in `ROUTER_MAX` (review: 8,000 bytes). A router `ROUTER_MAX`
  names must carry the map (review R1-2).
- **A step longer than 3,900 bytes becomes two anchors with a heading each** — Step 6 (record / resolution) and Step 7
  (gate / decide), each with a "(continued)" heading.
- **Harnesses read a reference as part of its command, each the way it already reads files** — the status graph
  appends the blanked reference to its blanked command copy; choice prompts and the handoff-marker writer set scan
  `references/`; model-enum and review-findings read the spawn site and the Step-6 block where they now live. *Why not*
  one shared "command text" helper: one more copy step per harness is smaller than a new script every harness calls.
- **Pointers name the reference** — `agents/slice-builder.md` reads Subagent Mode through the reader;
  `commands/execute.md`, the agent and `model-defaults.md` name `references/review.md` → Step 9 / Step 2. The workflow
  skill's pointers are command-level and needed no edit.
- **Phase 5 by probe** — the probe showed the reading path and Steps 1–5; a written round read back by the helper stays
  covered by test-review-findings-state.sh. Review round 1 (1 Heavy, 7 Light, all fixed in-phase) caught the router's
  no-new-round line, which had read only two sections and would have skipped Step 8 and the closing output.

## Commits

- `5729773` — feat(commands): make /craft:review a lean router
- `fccd69c` — test(scripts): bind a lean router's section map and size
- `9024878` — docs: describe the lean review command

## How (Diagram)

```mermaid
flowchart LR
  R["commands/review.md<br/>router ≤ 8,000 B<br/>Pre-flight · ## Sections · Auto Flow"] -->|anchor| X["scripts/reference-section.sh"]
  X --> F["references/review.md<br/>15 sections ≤ 3,900 B"]
  SB["agents/slice-builder.md"] -->|subagent-mode| X
  H1["test-reference-sections<br/>map ⇄ anchors, ROUTER_MAX"] --> R
  H1 --> F
  H2["status graph · choice prompts<br/>handoff marker · model-enum<br/>review findings"] -->|read as part of review| F
```
