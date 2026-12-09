# Lean commands — design record (epic-008)

> Started: 2026-12-09 · follows epic-007 (`lean-prime.md`, its Follow-up section) · cross-cutting: every slice of
> epic-008 reads this.

## Finding

A command's whole text is injected when it runs. Measured on the working tree, 2026-12-09:

| File | Bytes | Largest `##` sections | Harnesses naming it |
|---|---|---|---|
| `commands/execute.md` | 118,862 | Autopilot run 44 K · parallel Procedure 27 K · Sequential path 10 K · Pre-Assertions 8 K | 14 |
| `commands/commit.md` | 85,236 | Procedure 33 K · Epic-close Mode 18 K · Pre-Assertions 7 K · Mode Detection 6 K | 7 |
| `skills/workflow/SKILL.md` | 73,124 | Autonomy Taxonomy 17 K · The Nine Phases 16 K · Phase Transition Rules 8 K | 7 |
| `commands/onboard.md` | 43,101 | Migration 10 K · Profile Config 6 K · Greenfield 5 K | 3 |
| `commands/review.md` | 37,499 | Procedure 24 K · Pre-flight 3 K · Subagent Mode 3 K | 6 |

Marker sites in the four commands: `craft:choice` execute 10, commit 15, review 7, onboard 14; status markers
(`craft:writes` / `craft:reads`) commit 4, review 4, execute 2, workflow 6.

Unlike prime (epic-007), most of this text is not a mapping a script could take over: it is the procedure of a **mode**,
and one run follows one mode — Standard vs. Slice-finalize vs. Epic-finalize vs. Epic-close vs. Autopilot in commit;
parallel worktree vs. in-place vs. sequential vs. autopilot in execute; greenfield vs. migration in onboard; Phase-8
vs. advisory vs. Subagent Mode in review.

## The pattern

1. **The command is a router.** It keeps its frontmatter, the ensure-primed gate, the mode detection and what holds in
   every mode (the order of the assertions, the output frame, "What this command does NOT do"), and names for each mode
   the sections to read.
2. **`references/<command>.md` holds the mode sections**, each under `<!-- craft:anchor <a> -->` directly above its
   heading (epic-007's format), each at most 3,900 bytes — context-mode cuts one tool output above about 4 KB. A mode
   longer than that is several anchored sections, read in order.
3. **One reader**: `scripts/reference-section.sh <file> <anchor>` prints one section (prime's awk line, generalized and
   tested once). The commands call it with `${CLAUDE_PLUGIN_ROOT}/references/<command>.md`; in CRAFT's own repo the
   project's copy, as the helpers are resolved today.
4. **Markers move with their sentence** (epic decision). The harnesses read the reference as part of the command — a
   site count, a status marker or a pause-word sentence in `references/commit.md` counts for `commands/commit.md`.
5. **No behaviour change.** Same modes, questions, writes and outputs; a slice that finds a bug files it, it does not fix
   it on the way.

## Constraints

- A section a mode needs must arrive whole: at most 3,900 bytes, checked by the shared harness for every anchor.
- The `${CLAUDE_PLUGIN_ROOT}` placeholder is substituted in a command's injected text, not in a file read later — a
  section names helper paths the way `references/prime.md` does (slice-096's note).
- The router must name every anchor it may read, and every anchor must be named by a router (both directions, like
  `test-prime-report.sh`'s ACTION anchors).
- Phase 5 per slice: a headless probe (`claude -p --plugin-dir`, scratch copy, a fixture); before the release one human
  end-to-end run.

## Acceptance (epic level)

- Each router well below its current size (target: execute ≤ 20 KB, commit ≤ 15 KB, review ≤ 8 KB, onboard ≤ 8 KB,
  workflow skill ≤ 15 KB — set per slice in its plan).
- Every harness green, with the references read as part of their command.
- The human end-to-end run (a slice from plan to commit, one autopilot run) behaves as before.
