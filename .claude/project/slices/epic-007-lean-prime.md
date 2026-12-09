# Epic 007 — Lean /craft:prime

> Completed: 2026-12-09 (started 2026-12-09)
> Slices: 4/4 landed · sequential, each committed directly on main
> Merge: trunk-based, no merge

## Vision

Every session start injects `commands/prime.md` in full (54,810 bytes ≈ 14k tokens) plus intent, rules
and roadmap in full — in easyBeleg ≈ 50k tokens of messages right after prime, most of it rules that map
helper output to status lines and are needed only when a check is not green. When the epic is done,
`/craft:prime` runs one script, `scripts/prime-report.sh`, that calls the existing helpers and prints the
finished status block plus `ACTION=` lines for whatever needs a question or an abort; `prime.md` is about
4 KB and reads a section of `references/prime.md` only for an `ACTION=` line it got. Project knowledge loads
as a one-line summary and a heading index with line numbers — `## Tabus (Anti-Patterns)` and
`## Code Conventions` of rules.md stay loaded in full — and the phases read the sections they need. Out of
scope: the status block's format and behaviour do not change; offers that write stay Level 1 (the script
proposes, never writes); the helpers stay the single source of their values; the Rules ↔ State drift check
stays the agent's judgment; the Senior-Developer baseline stays loaded; the same pattern for `execute.md`,
`commit.md`, `onboard.md`, `review.md` and `skills/workflow/SKILL.md` is a follow-up epic. Design record:
`.claude/project/design/lean-prime.md`.

## Slices (4/4)

- [slice-094 — prime-report-checks](./slice-094-prime-report-checks.md) — `scripts/prime-report.sh` runs prime's deterministic checks in one call and prints their status lines plus `ACTION=` lines, every status-line variant covered by a harness
- [slice-095 — prime-report-slices](./slice-095-prime-report-slices.md) — the active-slice scan, stale detection and the recommended next action moved into the script, phase labels bound to `/craft:status`
- [slice-096 — prime-md-lean](./slice-096-prime-md-lean.md) — `commands/prime.md` shrank from 54.8 KB to about 4.5 KB; its rules and offers live in `references/prime.md`, read one anchored section per `ACTION=` line
- [slice-097 — knowledge-index](./slice-097-knowledge-index.md) — prime and plan load the project knowledge as an index of about 2.5 KB (headings with line numbers, the Tabus in full) instead of the whole files

## Epic Decisions

- **Epic of four slices, not one** (2026-12-09) — eight harnesses pinned prime.md text, the script had to reproduce
  ~13 checks with a case per status-line variant, and the knowledge index touches the phase commands. Sequential order:
  the script first, prime.md shrinks only once the script prints everything, the index last.
- **Reference file at `references/prime.md`** (2026-12-09) — at the plugin root, reached through
  `${CLAUDE_PLUGIN_ROOT}`. Not `docs/` (the published GitHub Pages site); not under `commands/` (a Markdown file there
  risks being registered as a command).
- **Tabus and Code Conventions of rules.md stay loaded in full at prime** (2026-12-09) — they apply to every change;
  every other section becomes a heading index with line numbers. slice-097 refines it: when both do not fit under
  context-mode's ~4 KB cut, Code Conventions is given as a line range, the Tabus always in full.
- **The Senior-Developer baseline stays loaded at prime** (2026-12-09) — the stance active in every phase, planning and
  review included.
- **The Rules ↔ State drift check is not scripted** (2026-12-09) — it judges free-form rules against manifests, an
  agent's judgment, not a key mapping; it stays in prime.md, compact.
- **The handover's measurements and target shape live in `.claude/project/design/lean-prime.md`** (2026-12-09) — the
  starting point of the follow-up epic for the other large commands; it supersedes
  `handover/2026-12-09-lean-prime.md`.
- **The two descriptions of prime's checks** (2026-12-09, slice-094 R1-3) — until `prime-md-lean` landed, prime.md's
  mapping prose and `scripts/prime-report.sh` were two unbound copies; slice-096 resolved it: the script is the one
  implementation, references/prime.md keeps the sections verbatim as the text a human reads (superseding slice-094's
  "temporary double").

## Open follow-ups

- The same lean pattern for `execute.md`, `commit.md`, `onboard.md`, `review.md` and `skills/workflow/SKILL.md` — the
  follow-up epic the Vision names; the design record is its starting point. Slice-level follow-ups stay in their
  archives: slice-095 (R1-5, the phase labels' and the 7-day default's one declaration), slice-096 (R1-9, whether the
  reference sections shrink to their offer-only parts; onboard reading references/prime.md whole) and slice-097 (R1-9,
  further commands and agents that still read intent.md / rules.md whole).
- How an agent follows the lean prime.md and plan.md with the knowledge index is unshown so far — the next session
  started with `claude --plugin-dir` (or after the next release) shows it.
