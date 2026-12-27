# Slice 119 — acceptance-demo

> Completed: 2026-12-25
> Commits: e5bff6b..e0bd515 (direct on main) · epic-009 (autopilot-browser-pruefung), entry `acceptance-demo` · D44 (The hand-over)

## What

When an autopilot run over an epic with pages ends, the human now gets a short acceptance brief and chooses how to accept
it: `[D]` the agent demos the scenarios in a visible browser and records them, `[C]` they click a list themselves, `[S]`
they skip. Only then comes the merge question. Before, digest, click script and merge question came as one block. An epic
without pages runs as before.

## Why

Twice an epic counted as done although its UI had visible defects. The checks before a5 catch those, but only the human
can tell whether it feels right. So the demo is convenient, and a skip stands in the log — CRAFT cannot check whether
anyone clicked. The texts come from a helper, not from the agent's memory; the browser runs through the same allowlist as
the check; a helper always closes the window and the server. `/craft:test` 5a and Claude in Chrome are epic entries of
their own, to keep the review small.

## Walk-through

With every slice landed and the epic check passed, a5 prints the brief (`epic-digest.sh --brief`) and asks
`[D]/[C]/[S]` (`a5-acceptance`). On `[D]`, `visual-demo.sh` starts the server, opens the window and records; each step
shows "now: … — expected: …" in the chat; a step that fails halts the demo and the question comes again. On `[C]` the click
list is printed and the server runs until the merge answer. The choice stands in the epic plan's `## Autopilot Log`. A
defect the human finds is an `[N]` and a correction slice.

## Decisions

- **Core only; two new epic entries** (user, 2026-12-25): this slice builds the acceptance at a5 with agent-browser. The
  same choice in `/craft:test` 5a (`demo-in-test`) and the demo in the user's own Chrome (`demo-in-chrome`, D44: only when
  connected and wanted) are entries of their own in epic-009. *Why:* a reviewable diff; Chrome is a second path with
  other tools and without this helper's guards.
- **A third answer `[S]` skips the acceptance, and the log says so** (user, 2026-12-25). *Why:* CRAFT cannot check
  whether the human clicked; a visible skip is more honest than a claimed click. Amends D44's two-way choice.
- **The run's main session drives the demo, not a subagent** (agent). *Why:* D44 wants one chat line per step while it
  runs, and only the main session's lines appear live in the chat.
- **The digest helper stays the one generator** (agent): brief and scenario list are options of `epic-digest.sh`, never
  written from context (B22). For an epic with pages the scenario list is shown on `[C]`, not already in the brief.
- **`[C]` starts the pages' server** (`visual-measure.sh --serve`) and stops it after the human's answer (user,
  2026-12-25). *Why:* otherwise the list names URLs nothing serves.
- **A demo step that cannot be performed halts the demo**, says so and offers the scenario list; without ffmpeg the demo
  runs unrecorded and says so (user, 2026-12-25). Never a silent skip.
- **A defect the human notices is `[N]` plus a correction slice** (agent), as D44 / slice-117 route epic-check findings; the
  gate then asks for a fresh check by itself.
- **Both a5 stops stay typed** (agent): they are cache-guard stops, each with its own arm and disarm.
- **Probed on agent-browser 0.41.0** (2026-12-25, sub-task 1): under a deny-default policy recording needs the actions
  `recording_start` / `recording_stop`; `--headed --input-mode smooth` holds across the calls of one session; without
  ffmpeg only `record start` fails (exit 1), the steps go on.
- **`visual-browser.sh` stays the one door** (agent): the demo is its `--demo` mode with a fourth policy, not a second
  allowlist; `visual-demo.sh` only adds start, stop and cleanup. `close` passes with its own exit status behind an
  expired login, or a closed window would be reported as still open (found by the new harness).
- **The server of `[C]` runs until the merge question is answered** (agent): the click walk needs no stop of its own.
- **No CHANGELOG entry in this slice** (agent): `[Unreleased]` is empty although slices 106–118 landed — the project
  writes the section at the release, not per slice. Deviates from sub-task 6's list.
- **Headless probe of a5** (2026-12-25, `claude -p … --plugin-dir`, a scratch project, Sonnet): the run printed the brief,
  asked `[D]/[C]/[S]` and stopped with no merge question; resumed with `D` it showed both steps, left a `demo.webm`,
  closed browser and server, logged `demo shown` and only then asked for the merge. Not probed live: `[C]`, `[S]`, a halted
  demo (pins and stub only), and the visible window (a human test).
- **Phase 5 passed by the user** (`[W]`, 2026-12-25), on the evidence report and the demo script for the visible window.

## Commits

- `e5bff6b` — chore(plans): bump slice counter to 120
- `6e379bd` — docs(rules): record secret files and dev access as none
- `fb18ac2` — feat(scripts): let the human accept an epic by demo, click or skip before the merge question
- `cae2abb` — docs: record the acceptance demo
- `e0bd515` — docs(rules): count the acceptance demo harness

## Follow-ups

- (human test, open) a live autopilot run on a UI project with `claude --plugin-dir`: `[S]` and a halted demo at a5
  — pinned and run against a stub only; `[C]` ran in a headless probe (Verification), not yet walked by a human.
- `scripts/test-reference-sections.sh` (over ten minutes) and `scripts/test-model-enum.sh` (about 22 minutes) are slow on a
  loaded machine: the first reads every section of `references/execute.md` anew, seconds per read.

## Verification

- All 39 harnesses green before the review; after its fixes the affected ones and the two slow ones again.
  `test-acceptance-demo.sh`: 78 checks, a real headless browser run with a film that decodes.
- Headless probe of a5 (Sonnet, a scratch project): brief → `[D]/[C]/[S]` → stop; `D` → both steps shown, `demo.webm`,
  browser and server closed, then the merge question.
- Headless probe of `[C]` (2026-12-27, Sonnet, a scratch project with one scenario): server started, the click list
  byte-equal, `click list` logged, then the merge question with the server still up; `Y` → merged, server stopped, port
  free. The execute lock stayed `held` (`not_owner`): each `claude -p --resume` answer is a process of its own.
- Phase 5: `[W]` by the user. Phase 8, round 1: one Heavy (R1-1, a server left by a dead session) and two Light findings,
  all fixed in-phase.

## How (Diagram)

```mermaid
flowchart LR
  G[Epic check: GATE=open] --> B[Brief: epic-digest.sh --brief]
  B --> Q{Demo / click / skip}
  Q -->|D| D[visual-demo.sh: window + recording]
  D -->|a step fails| Q
  D -->|all shown| L[Autopilot Log]
  Q -->|C| C[Click list, server running]
  C --> L
  Q -->|S| L
  L --> M{Merge question}
  M -->|Y| T[Trunk]
  M -->|N| K[Correction slice]
```
