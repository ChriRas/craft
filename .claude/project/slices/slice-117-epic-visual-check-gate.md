# Slice 117 — epic-visual-check-gate

> Completed: 2026-12-20
> Commits: 5709132..1de5358 (direct on main) · epic-009 (autopilot-browser-pruefung), entry `epic-visual-check-gate` · D44 (When, Evidence)

## What

An autopilot run asks the merge question at the epic's end only over a fresh browser check across every page the epic
built — or over the human's acceptance of its findings. Each slice carries its pages into the epic plan as it lands;
after the last slice the `ui-checker` measures and judges them once together on the epic branch, walking the whole UX
Demo Script; a lock lets a5 through only on fresh evidence, and the digest shows one visual line per slice and one for
the epic check.

## Why

D44 asks for one look across everything an epic built before it is signed off: a later slice can break an earlier
slice's page, which no single slice's check sees. The pages come from the landed slices by helper, because a block
written by hand at `/craft:epic` can be missing or stale. A finding stops the run instead of the autopilot planning its
own correction slices — that would be much larger and need the plan gate mid-run; the human decides: a correction
slice or `accept`. "Fresh" means newer than the last commit outside `.claude/plans/`, since plan bookkeeping changes no
page. Two slices naming one page by different URLs, or bringing different servers, become a `- conflict ::` line that
stops as cannot-run — never a guess.

## Walk-through

When a slice lands in a3, the new section `a3-visual` runs: first the `land` lock, then `visual-measure.sh --collect`
carries the slice's visual block into the epic plan's `## Test Strategy`, then the demo block gets its
`- Visual check:` line (passed / accepted by you / Phase 5 by you / no pages). When s1 finds nothing left to build,
`a4-epic-check` runs: first `gate` decides whether a fresh acceptance already suffices; otherwise it measures the epic
plan, starts the server, has the `ui-checker` walk the whole demo script, records the round with `append`, stops the
server and asks `gate` again. Open → a5, which checks `gate` itself once more and then shows the digest with the
visual lines; closed → ⛔ with the findings, the ready `accept` command for the human and the re-run, the lock released.
A later code commit makes an acceptance or a pass stale again.

## Decisions

- **The epic check stops; the human decides** (user, 2026-12-20): a Heavy finding, a fail with nothing to judge or a
  check that cannot run stops the run with a ⛔ (findings, the `accept` command, the re-run) — no autonomous correction
  slice. *Why not* the autopilot planning and building its own correction slices: much larger, and it needs the plan
  gate mid-run. Light findings pass, as in the slice check.
- **The human may accept the epic check's findings** (user, 2026-12-20): the stop prints the ready
  `visual-findings-state.sh accept` command on the epic plan for the human to run as `! <command>`; the re-run's gate
  reads the acceptance while it is newer than the branch's last commit — the slice `[W]`'s mechanism (slice-116 R1-1).
- **The epic check's pages come from the landed slices** (user, 2026-12-20): a3 carries each slice's visual block into
  the epic plan by helper — derived, never written by hand. *Why not* a block the human or planner writes at
  `/craft:epic`: it can be missing or stale.
- **The freshness rule and the digest lines are D44's** (agent, clear — D44 → *Evidence*): a passed epic check newer than
  the epic branch's last commit, no slice with pages without its passed check, one digest line per slice and one for
  the epic check.
- **"Newer than the last commit" ignores `.claude/plans/`** (agent): a project that tracks its plans commits the epic
  plan's own bookkeeping on the branch; that commit changes no page and must not age the check.
- **The modes live in the existing helpers** (agent; rules.md → a rule is never described twice): `--collect` in
  `visual-measure.sh`, whose header defines the block's grammar; `gate` in `visual-findings-state.sh`, beside `land` and
  `accept`. The new harness covers the epic path end to end.
- **a3's visual part becomes its own section `a3-visual`** (agent): a3 stands at 3,837 of reference-section.sh's 3,900
  bytes; the router's section map names the new anchors.
- **A collect conflict is doubt, never a guess** (agent): two slices naming a page with different URLs, or different
  server / login lines, leave the first and print `CONFLICT=`; the epic check then reads `cannot-run` and stops.
- **The conflict stands in the epic block** (agent, build): `--collect` writes each contradiction as a
  `- conflict :: <slice-id>: <what>` line (the grammar's sixth form, defined in `visual-measure.sh`'s header), so the
  measure of the epic plan reads it as `cannot-run` with `REASON=conflict:…` — the stop names it without a stored flag.
  `--collect` takes the epic plan as its argument (`--collect <epic-plan>`), the slice plan stays the positional one.
- **The collect's harness is the new one** (agent, build): `--collect` is covered in `test-epic-visual-gate.sh`, end to
  end with the gate, not in `test-visual-measure.sh` (which stays 182 green, unchanged).
- **The briefing names the new stop** (agent, build): `autopilot-briefing.sh`'s STOPS lines add "the epic check across
  every page before the end" — a run-start briefing that omits a human stop would mislead (slice-116 did the same for
  the visual stop).
- **The digest's epic line reads the gate itself** (agent, build): `epic-digest.sh` runs `gate` for
  `<epic-id>-<epic-slug>` rather than taking a value from the master; a gate that cannot run reads
  `closed — gate_unavailable`.
- **An aged acceptance names itself** (agent, Phase 5 demo): a code commit after the human's `accept` closes the gate
  with `accepted_older_than_branch:<at><<commit>` — the parallel of `check_older_than_branch` — instead of the earlier
  failing check's verdict, which read as if the acceptance had never happened; a4-epic-check's step 0 then checks again.
- **Autopilot only** (agent, clear): D44 → *When* places the epic check before a5; a sequential or hand-worked epic has
  no a5 and gets none here.

## Commits

- `5709132` — chore(plans): bump slice counter to 118
- `176e1a4` — feat(scripts): check the epic's pages before the autopilot's merge question
- `1de5358` — docs: record the epic check before the merge question

## Follow-ups

- (human test, open) a live autopilot run on a UI project with `claude --plugin-dir`: a3-visual collecting the pages,
  `a4-epic-check` spawning `ui-checker` across the whole UX Demo Script, its stop with the `! … accept` command, and a5's
  gate and digest lines.

## Verification

Phase 5 on automated evidence (rules.md → Workflow Rules), the human answered [W]: a real git fixture with a real
http.server and agent-browser 0.41.0 — two slices collected into one epic block, the epic measure failing on a too-wide
table, three Heavy findings closing the gate, `accept` opening it, a commit touching only `.claude/plans/` leaving it
open, a later code commit closing it again (`accepted_older_than_branch`, sharpened during the demo). Phase 8: round 1 —
R1-1..3 Heavy + Local (a leftover server before the measure, light dropped by `--collect`, the epic check outside the
budget guard) and R1-4..6 Light + Local (the stop's next step per reason, the epic note of `accept`, all four a3
phrases through the gate) fixed in-phase; the gate was clear. At commit green: epic-visual-gate 50, visual-findings
182, visual-measure 182, epic-digest 24, autopilot-briefing 70, status-graph 156, choice-prompts 18, toolchain 121,
execute-resume 189, epic-close 103, reference-sections 77, model-enum 133, docs-site, verify-run round 2 (6/6), and
`claude plugin validate`.

## How (Diagram)

```mermaid
sequenceDiagram
    participant M as Master (/craft:execute)
    participant VM as visual-measure.sh
    participant UC as ui-checker
    participant VF as visual-findings-state.sh
    participant H as Human
    M->>VF: a3-visual: land (slice plan)
    M->>VM: --collect epic plan ← slice block
    M->>M: demo block: - Visual check: <phrase>
    Note over M: last slice landed → a4-epic-check
    M->>VF: gate (fresh acceptance?)
    M->>VM: measure epic plan, --serve start
    M->>UC: judge pages + whole UX Demo Script
    UC-->>M: checker file
    M->>VF: append, then gate
    alt GATE=open
        M->>H: a5: digest (visual lines) + merge question
    else GATE=closed
        M->>H: ⛔ findings, ! accept command, re-run
    end
```
