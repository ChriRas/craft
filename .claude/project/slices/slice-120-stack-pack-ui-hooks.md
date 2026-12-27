# Slice 120 — stack-pack-ui-hooks

> Completed: 2026-12-27
> Commits: 9ce522d..80c9aef (direct on main) · epic-009 (autopilot-browser-pruefung), entry `stack-pack-ui-hooks` · D44 (Which slices)

## What

Every stack-pack now says where its stack keeps pages, how their assets are built, where seed data lives and which tool
suits layout tests. A slice that changes such a page without naming it for the browser check no longer lands in an
autopilot run; an interactive `/craft:test` shows a notice and the human decides.

## Why

D44 asked for the match and nobody had built it: a forgotten entry in the plan read `no pages`, and the page reached the
human unseen. Only the human releases an invisible change, and before the build — else the agent could argue its own check
away. In doubt the lock holds. Layout tests are recommended only: they belong in the project.

## Walk-through

While planning, CRAFT reads the pack's declaration and proposes the page, the asset build and the seed location. At the run's
start the master logs the human's releases into the epic plan, before any builder runs. Before a slice lands, a helper
matches the changed files against the UI paths. A page touched, none named and nothing released: the slice is held, the files
in the reason. The human names the page, or passes it with `/craft:test` and `[W]`.

## Decisions

- **Declaration and match in one slice** (user, 2026-12-27). *Why:* D44 → *Which slices* asks for the match of the pack's UI
  paths against the diff, and the design record gave it to `slice-visual-check`; no landed slice built it. Today a plan
  without a visual block lands as `no_visual_block` / `no pages`, whatever its diff touched. *Why not* the declaration
  alone: it would be text the planner may read, and the gap would stay.
- **Only the human releases a match** (user, 2026-12-27): the line "no visible change: <reason>" counts when the human
  approved it with the plan. *Why not* the builder: it would argue its own check away. *Why not* no way out: a renamed
  variable in a view would stop every run.
- **After the build the way out is the existing one** (agent): a blocked slice goes through `/craft:unblock` and
  `/craft:test`, where the human's `[W]` lands it (`phase5_by_human`).
- **The diff is the working tree** (agent, from a3): in an autopilot run the lock runs before `/craft:commit`, so the slice's
  work is uncommitted, untracked files included. Commits carrying the slice's footer count too.
- **The declaration goes into a file of its own under the pack's `references/`** (agent): three packs' SKILL.md sit at or
  next to the 120-line budget (api-platform, symfony, python), and only planning and the lock need it.
- **Layout tests are recommended, never installed** (user, 2026-12-27; the design record: they belong in the project's tests).
- **Pack values are researched, not remembered** (agent, D43): each carries its source and date.
- **Independent** (agent): `Depends-On: []`; slices 113–118 it builds on have landed.
- **A release counts only through the epic's log** (agent, build): `/craft:execute` a1 logs every `- no visible change ::` line
  of a plan still at `planning`, before any builder runs, and the lock honours a line only with that entry, same slice and
  reason. *Why:* a plan file does not show who wrote a line. *Limit:* a builder that forged the log line too would pass; it
  is forbidden to, and no script here can prove authorship.
- **The human's `[W]` now records on a plan without a visual block too** (agent, build): `accept` wrote nothing there, so a
  slice held for touched pages could never have landed — the verify round still reads `pass`, so a3 judged it `command`.
- **A user's own pack without a declaration only counts the plan** (agent, build), as without a pack; a malformed declaration
  or a declared pack that is not found is doubt and holds.
- **`- not ::` excludes** (agent, build): mail views and tests match a page's glob and are no page.
- **Only stack-bash says `- ui :: none`** (agent, build): plain PHP, Python and TypeScript projects can ship pages, so their
  packs name the usual paths; a library never matches (D44: in doubt the slice has a UI).
- **The asset build is a verify check named `assets`** (agent, build), not a new line in the visual block: Phase 5's commands
  run before the measure already, and the human's deny / ask rules judge it there.
- **`test-stack-packs.sh` caches helper answers by file content** (agent, build): 42 s instead of about ten minutes, the same
  checks and mutations. C8 would have made it slower still.
- **Headless probe** (2026-12-27, Sonnet, a scratch Laravel project, `--plugin-dir`): the run stopped at a3 with
  `ui_paths_touched`, named the file and both ways on, landed and committed nothing. Not shown: the `Status: blocked` write
  (the headless session refuses edits under `.claude/`), the release at the gate, the notice in an interactive `/craft:test`.

## Commits

- `9ce522d` — chore(plans): bump slice counter to 121
- `dbd448f` — feat(stack-packs): declare UI paths, asset build, seed location and layout tests
- `7a4e47d` — feat(scripts): hold a slice that changes a page its plan never names
- `80c9aef` — docs: record the UI-path match

## Follow-ups

- (human test, open) not shown live: the `Status: blocked` write of a held slice, a release approved at the plan gate, and
  the notice in an interactive `/craft:test` 5a.
- `scripts/test-model-enum.sh` (21 minutes) and `scripts/test-reference-sections.sh` (15 minutes) stay slow; the content cache
  this slice gave `test-stack-packs.sh` is a candidate for both.

## Verification

- All 40 harnesses green before the review; after its fixes every harness reading a changed file again, the two slow ones
  included. `test-ui-paths.sh`: 75 checks against real git projects and the real packs; `test-stack-packs.sh`: 52.
- Phase 5: `[W]` by the user. Phase 8, round 1: one Heavy (R1-1, the asset build as the only verify check) and six Light
  findings, all fixed in-phase; the fix cap (5) was exceeded by two small fixes, shown to the user before the commit.

## How (Diagram)

```mermaid
flowchart LR
    Pack["pack: references/ui.md"] --> Plan["/craft:plan"]
    Plan -->|"visual block"| Check["ui-checker"]
    Plan -->|"no visible change"| Gate["human: plan gate"]
    Gate --> Log["a1: epic log"]
    Pack --> Match["ui-paths-state.sh match"]
    Diff["slice diff"] --> Match
    Log --> Match
    Match -->|"untouched / released"| Land["lands"]
    Match -->|"touched"| Held["blocked, files named"]
    Check -->|"pass"| Land
    Held -->|"[W] or a named page"| Land
```
