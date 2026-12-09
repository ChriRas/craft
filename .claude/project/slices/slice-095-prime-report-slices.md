# Slice 095 — prime-report-slices

> Completed: 2026-12-09
> Commits: 1aa4390..3ee1f3d (on main, no PR) · epic-007 entry `prime-report-slices` · epic archive: epic-007-lean-prime.md (once the epic closes)

## What

`scripts/prime-report.sh` prints `/craft:prime`'s whole active-slice section itself instead of marking `SLOT=slices`:
one line per slice with its phase and sub-tasks, the handoff (`⊹`), blocked (`⛔`), orphan and stale
(`⚠ … untouched for N days`) markers, one line per open epic (`<n>/<m> entries landed`) and the recommended next action
— with no active slice but an open epic, that epic's next entry (`/craft:plan <entry>`). `scripts/test-prime-report.sh`
grew to 221 checks: every recommendation branch, the label binding to `/craft:status`, three new mutations.

## Why

- prime orders these cases by about 4 KB of prose rules today; as code every case is tested and costs no context at
  session start.
- The phase labels are not copied: the harness binds the script's map to `/craft:status`'s Phase-label tables in both
  directions (`--labels`), because an unbound copy is the rules.md tabu.
- prime itself does not change in this slice — slice-096 switches it.

### Walk-through

The script reads every plan under `.claude/plans/` through `example-regions.sh`, so examples in code blocks do not
count; for epic plans it asks `epic-entry-link.sh resolve` which entries landed; the stale threshold comes from rules.md
(default 7 days, never a slice in Phase 9). It prints the lines and picks the recommendation in prime step 8's order —
handoff, stale, blocked, one / several / none — a blocked slice co-firing with a workable one. Over 8 slices the oldest
fold into `+ N more slices`.

## Decisions

- **Epic plans get one line each** (user) — an open epic shows `<n>/<m> entries landed`; with no active slice the
  recommendation names the epic's next unlinked entry, or `/craft:commit` once every entry landed. *Why not* ignore them:
  a session start with an open epic and no slice gave the generic recommendation, although the next step is known.
- **The Status → phase-label map is bound to `commands/status.md`** — the harness compares `--labels` with status.md's
  two tables (8 statuses, 9 phase names) in both directions, the way `flow-state.sh --map` is bound. *Why not* have the
  script parse status.md: a command's prose is no runtime interface; *why not* grep the python source: a reformatted
  dict would read as a changed map.
- **`SLOT=slices` is replaced** by the section itself; `SLOT=project|drift|baseline` stay (the agent's judgment).
- **The clock is injectable** (`CRAFT_TEST_TODAY`, test-only) so day counts and stale verdicts are deterministic.
- **At most 8 slice lines; the oldest by `Started` fold** — prime says "keep the block under 20 lines" without a
  number; the status block above the slices is about 12 lines already.
- **Epics get their own header `Open epics:`** — an epic plan is no slice: "No active slices." stays true while an epic
  is open.
- **Several workable slices keep prime's literal line** `Multiple active slices — pick one to focus: /craft:continue
  <slice-NNN>` — the slices are listed right above it.
- **A landed prerequisite is said so on the ⛔ line** — prime step 8 case 3's note becomes
  `— the prerequisite has landed; /craft:unblock may just confirm.`
- **Deviations from prime.md's prose, on purpose** (review R1-4) — `prime-md-lean` states them as the rules: (a) the
  slice line carries `  ⊹ handoff`; (b) a stale threshold that is not a number of days is reported and the default
  used; (c) a scan that cannot run says so, `⚠ Active-slice scan incomplete: <cause>`, never a traceback in the block;
  (d) any `.md` under `.claude/plans/` without a slice / epic heading and ID is reported unreadable; (e) a blank line
  stands before every recommendation; (f) epics: `Open epics:` lines, a `· N line(s) not read as entries` tail when
  `resolve` ignored lines (then no close recommendation), the next entry or `/craft:commit` when no slice is active.

## Commits

- `1aa4390` — feat(scripts): print prime's active-slice section from prime-report.sh
- `6b4d2e0` — docs: describe the prime-report slice section
- `14a2372` — docs(design): record context-mode's 4 KB output cut in the lean-prime record (planning of slice-097)
- `3ee1f3d` — chore(plans): bump slice counter to 98

## Follow-ups

- R1-5 Light · Rethink · the copies are half bound — status.md's Phase-label table names no bound copy, and
  DEFAULT_STALE adds a fifth copy of the 7-day default; slice-096 decides the one declaration
- `Depends-On` in the recommendation (user, Phase 5) — with 095 → 096 → 097 the script says "pick one", although only
  095 is workable; prime step 8 does not know `Depends-On`, and changing that is new behaviour.

## How (Diagram)

```mermaid
flowchart LR
  P[.claude/plans/*.md] --> E[example-regions.sh]
  P --> R[epic-entry-link.sh resolve]
  RU[rules.md threshold] --> S[slice section]
  E --> S
  R --> S
  S --> L[slice / epic lines · ⚠ · ⛔]
  S --> N[Recommended next]
  T[test: status.md table] -.binds.-> S
```
