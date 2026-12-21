# Slice 118 — test-data-coverage

> Completed: 2026-12-21
> Commits: 93a00a0..80d762c (direct on main) · epic-009 (autopilot-browser-pruefung), entry `test-data-coverage` · D44 (Test data)

## What

A slice with pages now carries, from planning on, the steps the human will try — each with the data it needs, in a
`<!-- craft:demo -->` block in `## Test Strategy`. When data is missing or a step names none, the autopilot's plan gate
withholds `[Y]`, as for an open `NEEDS-HUMAN:` line; interactively `/craft:plan` asks at once: generate it, which
variations, into which seed file. The check after the build (a3, `/craft:test` 5a, the `ui-checker`) walks exactly
those steps.

## Why

The autopilot could check a page whose steps the human cannot try, because the data they need (a paid invoice with its
receipt) does not exist — and the gap showed only at the end. Now it shows at planning, where the question is cheap: the
plan gate is the lock, and the plan names the seed file. `DEMO_OPEN` is counted apart from `NEEDS_HUMAN`, so each keeps
its meaning; a `seed:` step counts as covered only with its `Seed:` sub-task, or it would be a promise without work; the
`ui-checker` never invents data to get past a step.

## Walk-through

Planning: `/craft:plan` step 3b writes, for a slice with pages, the demo block — `- step <n> :: <action> :: data …` per
step — and asks about missing data with `AskUserQuestion` (generate / it exists / leave it open); *generate* yields
`seed: <case> → <file>` plus the sub-task `Seed: …`. In an autopilot run the planner writes `missing:`, and an `[R]` note
turns it into `seed:`. `scripts/demo-steps-state.sh` reads the block (`STATE=`, `OPEN=`, `REASON=`), and the new
post-assertion P7 warns interactively. `scripts/plan-gate-state.sh` counts `DEMO_OPEN` per plan and `DEMO_OPEN_COUNT`
over awaiting plans; ap-gate offers `[Y]` only at 0. After the build, a3, `/craft:test` 5a and the `ui-checker` take
Try this from the `STEP=` lines; a step without its data is a Heavy finding.

## Decisions

- **Planning is the trigger; the plan gate is the lock** (user, 2026-12-20): the data a demo step needs is settled when
  the slice is planned, not discovered in Phase 5 — D44 → *Test data* ("missing data is asked at the plan gate (in an
  interactive run by `/craft:plan`)"). The ui-checker's Heavy finding for an unreachable step stays the backstop.
- **A demo block of its own** (user, 2026-12-20): `<!-- craft:demo -->` in `## Test Strategy`, one
  `- step <n> :: <action> :: data <…>` line per step, parsed by a new `scripts/demo-steps-state.sh` (its grammar once, in its
  header). *Why not* `- step` lines in the visual block: the visual block is what `--collect` merges into the epic plan
  and what the measure reads; demo steps are per slice and are no measurement. a3 now takes Try this from the block
  instead of deriving it from the trigger at landing, when nobody can check the data any more.
- **Open data holds the gate like `NEEDS-HUMAN:`** (user, 2026-12-20): a slice with pages but no demo block, a step
  without data, a `missing:` step, a `seed:` without its `Seed:` sub-task, or a malformed line counts as `DEMO_OPEN`; the
  plan gate withholds `[Y]` while it is above 0. An interactive `/craft:plan` asks at once (generate? which variations?
  business-coherent — D44 *Decided flow*: no meaningless mutations).
- **The plan names the seed file** (user, 2026-12-20): a yes to "generate" becomes `seed: <business case> → <file>` and a
  sub-task `Seed: <business case> → <file>`; the file is asked when unclear. `stack-pack-ui-hooks` later supplies the
  default location per stack; this slice does not wait for it (Depends-On `[]`, agent — ≥95 % clear).
- **The count stays apart from NEEDS-HUMAN** (agent): `plan-gate-state.sh` prints DEMO_OPEN beside NEEDS_HUMAN instead of
  adding the two — the gate shows which kind of question is open, and `NEEDS_HUMAN=` keeps its meaning for every reader.
- **Interactive `/craft:plan` warns, the gate holds** (agent, build): outside an autopilot run nothing reads DEMO_OPEN, so
  a new post-assertion P7 warns when `demo-steps-state.sh` reads anything but `none` / `complete`; step 3b asks per missing
  step with `AskUserQuestion` (generate / it exists / leave it `missing:`), the variations and the seed file as text.
- **The demo helper stays pure bash** (agent, build): `plan-gate-state.sh` has no python3 dependency, so its new caller
  must not bring one; the helper failing or printing no `STATE=` counts `DEMO_OPEN=1` — doubt holds the gate.
- **The ui-checker never invents data** (agent, build): a step whose data the page does not show, or one still
  `missing:`, is a Heavy finding naming the data as the step gives it — creating data to get past a step would pass a
  check the human's data cannot.
- **`seed:` is covered only with its sub-task** (agent): derived from the plan's own `## Sub-Tasks`, so a promise to
  generate data that no sub-task builds stays open — never stored as a flag.
- **An architect's note never answers a `missing:` step** (review R1-2): like a `NEEDS-HUMAN:` line, a `missing:` step
  turns into `seed:` only through the human's `[R]` note — whether data is generated, and which variations, is the
  human's answer at the gate. *Why not* let an autonomous revision settle it: DEMO_OPEN would drop to 0 without the
  human ever seeing the question.
- **P7 only warns** (review R1-4): leaving a step `missing:` can be the human's own choice in step 3b, so the closing
  output stays a success and the auto flow runs; the autopilot's gate and the visual check hold the open steps.

## Commits

- `93a00a0` — chore(plans): bump slice counter to 119
- `8ed3497` — feat(scripts): hold the plan gate while a demo step's test data is open
- `80d762c` — docs: record the demo steps and their test data

## Follow-ups

- (human test, open) a real interactive `/craft:plan` on a UI project with `claude --plugin-dir`: step 3b asking about
  missing data and writing `seed:` plus its sub-task, and a `slice-planner` run writing `missing:` that the plan gate
  shows as `Demo step` lines.

## Verification

Phase 5 on automated evidence (rules.md → Workflow Rules), the human answered [W]: a fixture epic with one
autopilot-planned UI slice — two `missing:` steps gave `OPEN=2`, `DEMO_OPEN_COUNT=2` and `RESULT=gate` with
`NEEDS_HUMAN_COUNT=0`; after `seed: … → database/seeders/DemoSeeder.php` and its `Seed:` sub-task, `STATE=complete` and
`DEMO_OPEN_COUNT=0`. Phase 8: round 1 — R1-1..2 Heavy + Local (the gate showing open steps only as codes, an architect's
note able to answer `missing:`) and R1-3..6 Light + Local (kind-word spellings and placeholders read as data, P7 turning
a plan partial, the `Seed:` match past the file's end, harnesses missing from the verify block) fixed in-phase, one fix
over the guide value; the gate was clear. At commit green: demo-steps-state 52, plan-gate-state 90, choice-prompts 18,
status-graph 156, visual-findings 182, epic-visual-gate 50, toolchain 121, example-regions 35, reference-sections 77,
model-enum 133, docs-site, verify-run round 2 (9/9), and `claude plugin validate`.

## How (Diagram)

```mermaid
flowchart LR
  P["/craft:plan 3b<br/>or slice-planner"] --> B["craft:demo block<br/>step :: action :: data"]
  B --> H["demo-steps-state.sh<br/>STATE / OPEN"]
  H --> G["plan-gate-state.sh<br/>DEMO_OPEN_COUNT"]
  G -->|"> 0"| Q["ap-gate: [Y] withheld<br/>human answers via [R]"]
  Q --> P
  G -->|"0"| R["build: Seed sub-task<br/>writes the data"]
  R --> T["a3 / 5a / ui-checker<br/>walk the STEP lines"]
  T -->|"data not shown"| F["Heavy finding<br/>names the data"]
```
