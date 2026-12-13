# Slice 105 — workflow-skill-lean

> Completed: 2026-12-13
> Commits: a2be565..10896ca (direct on main) · epic: [epic-008 — Lean commands](./epic-008-lean-commands.md)

## What

The workflow skill (`skills/workflow/SKILL.md`) shrank from 73 KB to a 9.9 KB core — Core Principle, the phase table,
the Knowledge Model, when Phases 1 and 2 run, how commands use the skill, and a `## Sections` map. Every other rule (the
phase details, the marker contract, choice prompts, the auto flow, the pause request, the gates, the worktree / handoff
rules) now lives in 37 anchored sections of `references/workflow.md`, each at most 3,900 bytes and read one at a time
through `scripts/reference-section.sh`. With it epic-008 is complete: all five large texts are routers.

## Why

Every phase loads the skill, and until now that cost 73 KB of context per phase although a phase needs two or three of
its rules. The 52 pointers were not rewritten: the `## Sections` map resolves each old title ("Pause record", "Session
Priming Gate") to its anchor, so the epic's riskiest slice touched no thirty files and harness pins. The split was made
mechanically, by line range, so that no behaviour changes: the text moved word for word, and a normalized diff shows it.

## Walk-through

A phase command points at, say, `skills/workflow/SKILL.md → Auto flow`. The agent reads the small core, finds the
anchors `auto-flow` and `auto-flow-verdict` in `## Sections` and prints them with `reference-section.sh` from
`references/workflow.md`. The harnesses read the skill together with its reference, the way a lean command's reference
counts as the command, and their counts equal the pre-slice baseline; `test-reference-sections.sh` holds the skill as a
router with its own size limit (15,000 bytes). The headless probe showed exactly this path: core → map → reader.

## Decisions

- **The reference lives at `references/workflow.md`** (user, 2026-12-12) — next to review, commit, execute and onboard:
  one format, one harness (test-reference-sections picks it up), one reading path `<plugin-root>/references/…`. *Why
  not* `skills/workflow/references/`: cleaner for a skill's layout, but a second path kind for the reader and a harness
  extension.
- **Pointers stay; the core's `## Sections` map resolves them** (user, 2026-12-12) — each moved section is listed by
  its old title and its anchor (e.g. "Pause record → `pause-record`"), so a pointer `skills/workflow/SKILL.md → Pause
  record` leads through the core to the anchor without guessing. Most frequent targets: Session Priming Gate (15),
  Pause record (10), Handoff marker lifecycle (8), The pause request (7) — 52 pointers in all. *Why not* rewrite all 52
  to name the anchor: ~30 files and many harness pins touched in the epic's riskiest slice.
- **Measured at planning** (plan, 2026-12-12) — the largest blocks: Auto flow 10.6 KB, marker contract 8.3 KB, Choice
  prompts 5.7 KB, Phase 8 4.6 KB, Handoff marker lifecycle 3.9 KB, Phase-7-dropped rule 3.0 KB, Worktree Execution Mode
  2.9 KB — each over or near one section, so they split over several anchors.
- **Lesson from slice-104 applied** (plan, 2026-12-12) — sub-headings at every level (`##`–`#####`) become bold lines
  inside a grouped section; the unanchored-heading check now guards it, and the router says "one section per call".
- **Epic link and dependencies** (plan, 2026-12-12) — refines epic-008 · `workflow-skill-lean`; `Depends-On: []`, since
  slices 099–104 have landed; one slice.
- **The split is mechanical, by line range** (build, 2026-12-12) — a script moved 968 lines in 37 anchored sections word
  for word (sub-headings → bold lines, `---` separators dropped) and a normalized diff against the old file showed only
  those changes plus the eight new `(continued)` headings. The core is 9,860 bytes; the largest section is
  `auto-flow-verdict` at 3,455 bytes.
- **Harnesses read the skill with its reference** (build, 2026-12-12) — status-graph, handoff-marker, pause-watch and
  flow-state read `skills/workflow/SKILL.md` + `references/workflow.md` together, the way a lean command's reference
  counts as the command; their pass counts equal the pre-slice baseline (147, 90, 219, 194). Two scopes are narrowed on
  purpose: `test-choice-prompts.sh` scans `references/*.md` **except** `references/workflow.md` (the convention is written
  there, it is no site; the skill was never in scope — totals unchanged: choice 95 · typed 3 · none 15 · sequence 5 ·
  content 29), and `test-handoff-marker-state.sh` counts a reference as a reader command only when a command of its
  name exists. `test-reference-sections.sh` finds a router at `commands/<c>.md` or, when none exists,
  `skills/<c>/SKILL.md` (`ROUTER_MAX workflow 15000`), plus four workflow mutations that go red.
- **Finding, not fixed here: the reader is slow** (build, 2026-12-12) — `reference-section.sh` takes ~2–3 s per call on
  a 70–110 KB reference (it runs `example-regions.sh` over the whole file each time), and `test-reference-sections.sh`
  took 9 min on a loaded machine (load 5–7); this slice adds 37 anchors to the ~143 it measures. A roadmap candidate, not
  in scope (no behaviour change).
- **Stale fact corrected in `plugin-architecture.md`** (build, 2026-12-12) — its tree called the skill "the 8-phase loop";
  the line now reads "the 9-phase loop — the core", as the skill's own title says.
- **Phase 5 probe** (test, 2026-12-13; user: W) — `claude -p "/craft:build"` (sonnet, scratch copy, a fixture slice): the
  agent read the core, found `## Sections` and fetched `auto-flow`, `auto-flow-verdict`, `pause-request`,
  `pause-request-rules` and `choice-prompts-continued` through `reference-section.sh`, whole. Observed: it read four
  sections in **one** call (10.7 KB, not cut in that run) against "one section per call" — a follow-up candidate; it did
  not chain the flow, citing the rule it read (headless, no clicks — B30, the old behaviour). Not shown: interactive
  chaining — the epic's human end-to-end run.

## Commits

- `a2be565` — feat(skills): read the workflow skill's sections from references/workflow.md
- `c49f1d1` — docs: describe the lean workflow skill
- `10896ca` — docs(rules): name the workflow skill as a router in the reference harness

## Follow-ups

- R1-3 Light · Rethink · the 9,860-byte core is itself over context-mode's ~4 KB cut when read as a file (slice-builder, CRAFT's own repo by relative path) — a cut Read can lose the ## Sections map and the plugin-root instruction; no regression (the 73 KB file was cut worse), but the 15 KB budget assumed an injected router
