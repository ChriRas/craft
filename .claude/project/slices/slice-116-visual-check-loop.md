# Slice 116 — visual-check-loop

> Completed: 2026-12-20
> Commits: bf4ba0b..4270a0f (direct on main) · epic-009 (autopilot-browser-pruefung), entry `visual-check-loop` · D44 (When, Loop cap, Cannot run, Evidence)

## What

An autopilot run now checks every slice that changes a page in the browser before it lands. Passing the checks by
command no longer suffices for such a slice: after the verify pass the builder measures the pages, has the independent
`ui-checker` judge them and loops its Heavy findings back to itself, three rounds at most. A check that cannot run, or a
finding that comes back, stops the run with a ⛔, and a3 does not land such a slice.

## Why

- Twice an autopilot reported an epic done while its UI had visible defects (easyBeleg); D35 tests function, not what
  the page shows. D44 adds the browser check, and in an autopilot run it now gates Phase 5 and the landing.
- The stop goes through `blocked`, like the ping-pong breaker (slice-052), so that after `/craft:unblock` the next run
  checks again without an interactive Phase 5.
- The checker's server is started by a helper and the rounds, the lock and the human's acceptance are derived from the
  plan by a helper — rules held only in prose did not hold in this project (slice-114).
- The planner writes the visual block for a page, or the check never runs.
- Review round 1 found that a human's `[W]` after a stop would be overruled by a3's lock; the `[W]` now leaves a trace.

## Walk-through

`verify-run.sh` passes, then `/craft:test` → Subagent Mode step 0b runs: `visual-measure.sh` measures (no block → 0b
passes), `--serve start` starts the block's server, the builder spawns `ui-checker`, `visual-findings-state.sh append`
records the round, `--serve stop` ends the server. `pass` → `Status: review`. `fail` → `loop` reads the rounds: without a
trip the builder writes one `Visual <V-ID>` sub-task per Heavy finding and `Status: implementing`, builds them, and Phase 5
runs again from 0a; on a trip or a `cannot-run`, `blocked` at `testing` with the escalation package and the command to go
on. In a3, `land` decides before `/craft:commit`; `LAND=no` → `blocked`, and the run stops. Since review round 1 the lock
runs before the demo block; `land` answers `accepted_by_human` while the acceptance is the last round and no full
verification round is newer, and a3 then records `Phase 5 by you ([W])`. 0b first stops a server an interrupted run left
behind and stops on a fail without a Heavy finding; the run-start briefing names the visual stop.

## Decisions

- **A stop of the visual loop goes through `blocked`** (user) — `Blocked-status: testing` with the escalation package,
  as the ping-pong breaker does. *Why not* the `awaiting-test` pause: it hands Phase 5 to an interactive session; after
  `/craft:unblock` the next autopilot run checks again by itself.
- **The checker's server is started and stopped by a helper** (user) — `visual-measure.sh --serve start|stop`, judged
  against the deny / ask rules like the measure's server line. *Why not* the builder from prose, or screenshots only:
  prose did not hold here, and screenshots cannot walk the Try-this steps.
- **The loop cap is a fixed 3; the per-project override comes later** (user) — D44 calls it overridable; a
  `Visual-rounds` key is a follow-up. *Why not* now: the diff was already large, the key adds cleanly afterwards.
- **The slice-planner writes the `craft:visual` block** (user) for an entry that changes a page, or a `NEEDS-HUMAN:`
  line. *Why not* pack-based detection: that is `stack-pack-ui-hooks`'s, not landed.
- **The rounds are derived, never stored** — the failing `### Check` rounds since the last pass; a Heavy finding at the
  same `<page>@<where>` as in the round before is `returning`, a Light one never trips; a cannot-run round neither counts
  nor resets. After `/craft:unblock` the count stands.
- **a3's lock stops through `blocked` at `testing`** — a `LAND=no` slice at `committing` has no way back to Phase 5;
  `/craft:unblock` restores `testing`. A new row `/craft:execute → blocked`. Since review round 1 the lock runs before
  the demo block, so a slice that does not land writes nothing into the epic plan.
- **The human's `[W]` lands the slice, and leaves a trace a3 reads** (user, review R1-1, option A) — `/craft:test`'s
  `[W]` branch, interactive only, runs `visual-findings-state.sh accept` (an `### Accepted` round); `land` answers
  `accepted_by_human` while it is the section's last round and no full verification round is newer, a3 records `Phase 5
  by you ([W])`, `loop` reads it like a pass. Pinned: no Subagent Mode or builder text names `accept`. *Why not* a
  prose-only rule (finish such a slice interactively): prose rules did not hold here. Not forgery-proof against a
  builder that ignores its prose, but auditable.
- **The visual loop is autopilot-only** — parallel worktree mode has no step 0a, so `.craft/visual/` always lives in
  the main checkout (slice-113's open note).
- **The shared rule matcher strips `exec` as a wrapper** (user; found building) — `exec python3 -m http.server` passed a
  deny rule on `python3`, in a server line and a verify check alike; `exec` (`-a <name>`, `-c`, `-l`) joins env / sudo /
  doas, which only adds refusals.
- **`--serve` is a mode of `visual-measure.sh`, not a new helper** — the block's parser, the rule check, the ready wait
  and the evidence directory exist once; a recorded group is stopped only while its leader's start time is the one the
  start recorded — doubt is `cannot-run`, never a foreign process signalled.
- **The Subagent Mode delegates the check to 5a's steps 1, 3 and 4** in prose, without a `craft:delegates` token (that
  token forbids a status write, and 0b writes `implementing` and `blocked` — two new table rows).
- **The visual loop-back mirrors the review's Step 8** — one `Visual <V-ID>` sub-task per Heavy finding and a decision
  line worded apart from a3's review loop-back pattern. The stop's type: `decision` for a trip or a fail, `access` for a
  `session_…` / `refused:…` reason, `external` for any other cannot-run.

## Commits

- `bf4ba0b` — chore(plans): bump slice counter to 117
- `9afb529` — fix(scripts): judge a command behind exec against deny / ask rules
- `298ae15` — feat(scripts): loop the visual check in an autopilot run and lock its landing
- `4270a0f` — docs: record the visual check loop

## Follow-ups

- R1-4 Light · Rethink · `returning` matches on `<page>@<where>` only: two different Heavy defects at the same place (or
  two page-wide `-` findings) trip after round 2 — consider the deviation or the measure identity, or excluding `-`.
- (decision) the `Visual-rounds` key in `craft-profile.md` → `## Autopilot`, with its bound copies — the per-project
  override of the cap of 3.
- (human test, open) a real slice-builder running 0b — spawning `ui-checker`, the loop-back, the `blocked` stop, a
  `[W]` after it — and a3's lock in a live autopilot run on a UI project with `claude --plugin-dir`.

## Verification

Phase 5 on automated evidence (rules.md → Workflow Rules), the human answered [W] twice: first on a fixture run end to
end (a real agent-browser measure failing, `--serve` start / stop, a returning Heavy finding → `TRIP=returning`, a3's
`land` → `LAND=no`, the matcher catching `cd site && exec python3 …`); after the loop-back on the acceptance path (0b's
stop → `accept` → `LAND=yes accepted_by_human`, superseded by a later verification round). Phase 8: round 1 — R1-1
Heavy + Rethink (a human's `[W]` overruled by the lock) looped back and built, R1-2/3/5/6/7 Light + Local fixed in-phase,
R1-4 a follow-up; round 2 — R1-1 holds, R2-1..3 Light + Local fixed in-phase. At commit green: visual-findings 182,
visual-measure 182, verify-run 80, status-graph 156, choice-prompts 18, autopilot-briefing 70, delete-safe 148,
handoff-marker 90, readonly-context 66, reference-sections, model-enum, docs-site, and `claude plugin validate`.

## How (Diagram)

```mermaid
sequenceDiagram
    participant B as slice-builder
    participant V as verify-run.sh
    participant M as visual-measure.sh
    participant C as ui-checker
    participant F as visual-findings-state.sh
    participant X as execute a3
    B->>V: 0a — checks by command
    V-->>B: RESULT=pass
    B->>M: 0b — measure, then --serve start
    B->>C: judge (Try-this, screenshots, design)
    C-->>B: checker.md
    B->>F: append, then --serve stop
    alt VERDICT=pass
        B->>B: Status: review → Phase 6
    else fail, TRIP=-
        B->>B: Visual sub-tasks, Status: implementing → Phase 4
    else trip or cannot-run
        B->>B: Status: blocked (testing) + handoff ⛔
    end
    X->>F: land --phase5 command|human
    F-->>X: LAND=yes → /craft:commit · LAND=no → blocked, stop
```
