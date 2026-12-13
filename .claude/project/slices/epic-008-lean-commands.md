# Epic 008 — Lean commands

> Completed: 2026-12-13 (started 2026-12-09)
> Slices: 7/7 landed · sequential, each committed directly on main
> Merge: trunk-based, no merge

## Vision

Every run of a CRAFT command injects its whole text: `commands/execute.md` 119 KB, `commands/commit.md` 85 KB,
`skills/workflow/SKILL.md` 73 KB, `commands/onboard.md` 43 KB and `commands/review.md` 37 KB (≈ 90k tokens together),
although one run follows one mode — a Standard commit never reads Epic-close, an autopilot run never reads the parallel
worktree path. When the epic is done, each of these is a lean router: it detects the mode and holds what always applies,
and reads the section its mode needs from `references/<command>.md` through one shared helper,
`scripts/reference-section.sh`, each section under context-mode's ~4 KB output cut; `/craft:prime` (epic-007) uses the
same helper. Every binding marker (`craft:writes` / `craft:reads`, `craft:choice`, `craft:pause-word`, `craft:flow`)
moves with its sentence, and every harness that pins command text reads the reference as part of the command. Out of
scope: no command changes behaviour — the same modes, questions, writes and outputs; no new helper logic beyond the
section reader; the smaller commands (plan, build, test, …) stay as they are. Design record:
`.claude/project/design/lean-commands.md`.

## Slices (7/7)

- [slice-099 — reference-sections](./slice-099-reference-sections.md) — the one reader `scripts/reference-section.sh` and the harness that holds every `references/*.md` to the anchor format
- [slice-100 — review-lean](./slice-100-review-lean.md) — `/craft:review` reads under 8 KB per run instead of 37.5 KB
- [slice-101 — commit-lean](./slice-101-commit-lean.md) — `/craft:commit` reads about 14 KB per run instead of 85 KB
- [slice-102 — execute-lean](./slice-102-execute-lean.md) — `commands/execute.md` from 119 KB to 55 KB, its parallel and sequential paths in `references/execute.md`
- [slice-103 — execute-autopilot-lean](./slice-103-execute-autopilot-lean.md) — the autopilot path moves out too; `commands/execute.md` at 12.8 KB
- [slice-104 — onboard-lean](./slice-104-onboard-lean.md) — `/craft:onboard` becomes a 7.7 KB router over `references/onboard.md`
- [slice-105 — workflow-skill-lean](./slice-105-workflow-skill-lean.md) — the workflow skill from 73 KB to a 9.9 KB core with a `## Sections` map over `references/workflow.md`

## Epic Decisions

- **Seven slices, sequential, infrastructure first** (user, 2026-12-09) — the shared section reader and its harness
  first; then from the smallest command (review) to the riskiest (execute's autopilot path); the workflow skill last,
  since every command points into it.
- **Phase 5: a headless probe per slice plus one human end-to-end run before the release** (user, 2026-12-09) — each
  slice probes its command with `claude -p --plugin-dir` on a scratch copy against a fixture; before the release the user
  runs a real slice from plan to commit and one autopilot run with `--plugin-dir`.
- **The release follows the epic** (user, 2026-12-09) — epic-007's lean prime and this epic ship together.
- **Measurements and the pattern** live in `.claude/project/design/lean-commands.md` (cross-cutting).

Promoted to `rules.md`: *Markers move with their sentence* (a marker travels into `references/<command>.md` with the sentence it binds).

## Open follow-ups

- The human end-to-end run before the release (Epic Decisions, Phase 5): one real slice from plan to commit and one autopilot run with `--plugin-dir`.
- The release that ships epic-007 and this epic together.
- slice-105 carries its own follow-up (the core read as a file exceeds context-mode's ~4 KB cut) and notes on the slow reader — see its archive.
