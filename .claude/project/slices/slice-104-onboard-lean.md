# Slice 104 — onboard-lean

> Completed: 2026-12-12
> Commits: aab5f15..edb72da (direct on main) · epic: [epic-008 — Lean commands](./epic-008-lean-commands.md)

## What

`/craft:onboard` no longer injects 43 KB of command text: a 7.7 KB router detects greenfield or migration, runs
Pre-flight and the Pre-Assertions, and reads only its mode's sections from `references/onboard.md` (19 anchors), one at a
time through `scripts/reference-section.sh`. Modes, questions, writes and outputs are the same as before. The fourth of
epic-008's five large commands is lean.

## Why

- The command text is the largest single item in the context, although one run follows one mode — a greenfield run
  never reads the migration steps.
- The epic's pattern (`.claude/project/design/lean-commands.md`): the router keeps what every run needs, each section is
  at most 3,900 bytes (context-mode cuts any output above ~4 KB), markers move with their sentence, no behaviour change.
- Post-Assertions, Output and the error table moved too — together ≈ 6.5 KB, they would have broken the 8 KB budget.
  Each shared sub-procedure is an anchor of its own: one copy, two readers.
- The headless probes found two gaps in the router (an unnamed `tool-health` anchor, no "one section per call"), the
  review a cut section — all fixed before the commit.

## Walk-through

`/craft:onboard` → the router reads prime's `tool-health` section and checks the tools, detects the mode, runs A1–A3;
then it reads `error-handling`, and its mode's sections in order — greenfield `greenfield-scan`, `greenfield-write`;
migration `migration-inventory`, `migration-confirm`, `knowledge-split`, `migration-index`. When a step names a
sub-procedure it reads that anchor (`stack-pack-detection`, `language-config`, the `profile-*` anchors,
`permission-allowlist`, `local-state-gitignore`, `statusline-tap`); at the end `post-assertions` and `output-format`
(also on a user cancel). The harnesses read the reference as part of the command; the `## Sections` map is checked in
both directions.

## Decisions

- **Router target 8,000 bytes** — the epic's acceptance line (`onboard ≤ 8 KB`); the kept parts (Purpose, Pre-flight,
  Pre-Assertions, What NOT) are ≈ 4.3 KB, the map and the reading order ≈ 2 KB. Final router: 7,746 bytes.
- **Post-Assertions, Output Format and Error Handling move into the reference** — the router keeps the order (run P1–P5
  after the procedure) and reads them. *Why not* keep the assertion frame in the router as commit did: commit's frame is
  short, onboard's P-steps are 3.7 KB.
- **Each shared sub-procedure is its own anchor**, read from both modes — one copy, two readers, as before.
- **Sub-headings inside a grouped section become bold lines** — a section ends at the next heading of any level, so step
  groups, the Stack-Pack Detection table and proposal, the Permission Allowlist tiers, the P-steps and the knowledge-split
  parts keep their titles as `**…**` lines; test-stack-packs finds the table under its `**Detection table**` line.
  Promoted to `rules.md` (Stack & Tools, the reference harness), which test-reference-sections now enforces.
- **Text moved verbatim** — a normalized diff of the old command's lines 95–761 against the reference shows two changes
  only: greenfield step 2 names `stack-pack-detection` instead of "the table below", and the "Step 2 (continued)"
  heading. Review round 1 then fixed four cross-references the move had left vague (below).
- **plugin-architecture.md lists every reference file** — it listed only `prime.md`; slices 100–103 had not added theirs,
  so review, commit and execute were added with onboard.
- **Phase 5: two headless probes, each up to the first dialog stop** (user) — `claude -p "/craft:onboard (headless probe
  …)" --plugin-dir <repo>`, `CLAUDE_PROJECT_DIR` unset, Write / Edit / Task / Agent disallowed; scratch repos for
  greenfield (README + TypeScript `package.json`) and migration (`CLAUDE.md` + `.claude/commands/deploy.md`). Round 1:
  both reached the right first question, but guessed an anchor `preflight-step-1` for Step 1's pointer and read two
  sections in one call, over the 4 KB cut. Fixed in the router (Step 1 names `tool-health`; "one section per call").
  Round 2: each section in a call of its own, no cut, fixtures unchanged. Unshown by a probe: everything past the first
  question — the verbatim move and the harnesses cover it. Passed `[W]` on verify-run round 1 (6/6) and all 31 harnesses.
- **Review round 1** — 1 Heavy, 4 Light, all local, all fixed in-phase: R1-1 two `#####` headings in `knowledge-split`
  were not demoted (the build demoted `##`–`####` only, and the normalized diff matched `#####` as-is), so the reader cut
  the section after 21 lines and every migration run would have lost the Notes triage and the oversize warning;
  R1-2 test-reference-sections now fails on a heading in a router's reference that no anchor opens (mutation fixture,
  checked against the original defect); R1-3 greenfield's size check names the `knowledge-split` warning it reuses;
  R1-4 the Pre-flight note names prime's `local-state-gitignore` / `statusline-tap` anchors; R1-5 the map reads
  `output-format` on a user cancel too.
- **Epic link and dependencies** — refines epic-008 · `onboard-lean`; `Depends-On: []`, since slice-099 (the reader)
  had landed.
- **test-worktree-kinds went red once under load** — the `prunable` fixture failed while all 31 harnesses ran in
  parallel and passed 46/46 alone; this slice does not touch it. Observation only, like B45.
- **Observation, not fixed** — migration step 2's report counts root `CLAUDE.md` in "Found <N> assets in .claude/"; the
  wording predates this slice.
- **Follow-up for the other routers** — `commands/review.md` carries the same "Read each whole" sentence without "one
  section per call"; batching two sections there would hit the same cut. Candidate for the workflow-skill-lean slice or
  a small fix.

## Commits

- `aab5f15` — docs(rules): give the onboard router its ROUTER_MAX
- `dbf5b5a` — feat(commands): read onboard's procedures from references/onboard.md
- `edb72da` — docs: describe the lean onboard router

## How (Diagram)

```mermaid
flowchart LR
  R["commands/onboard.md<br/>router 7.7 KB<br/>Pre-flight · A1–A3"] --> E[error-handling]
  E -->|greenfield| G1[greenfield-scan] --> G2[greenfield-write]
  E -->|migration| M1[migration-inventory] --> M2[migration-confirm] --> M3[knowledge-split] --> M4[migration-index]
  G1 & G2 & M3 & M4 -.->|a step names it| S["shared sub-procedures<br/>stack-pack-detection · language-config<br/>profile-config / -knobs / -knobs-continued / -preset<br/>permission-allowlist · local-state-gitignore · statusline-tap"]
  G2 --> P[post-assertions] --> O[output-format]
  M4 --> P
```
