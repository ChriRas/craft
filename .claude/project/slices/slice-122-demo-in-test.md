# Slice 122 — demo-in-test

> Completed: 2026-12-29
> Commits: f709656..98fe3bc (direct on main) · epic-009 (autopilot-browser-pruefung), entry `demo-in-test` · D44 (amended)

## What

An interactive `/craft:test` for a slice whose plan names pages now offers, after the visual check, the choice only an
autopilot run's end had before: the agent demos the Try-this steps in a visible browser and records them, or the human
clicks them. Both end in 5c's *How was it?*.

## Why

After a complete demo the server runs again, so the human can still click; only their answer ends it. There is no skip,
because 5c records the judgment either way, and a halted demo goes back to the choice. How a demo is driven is written
once (`references/execute.md` → `demo-drive`), and both callers read it. Outside the plan, a flaky login fixture from
slice-121 was fixed (a commit of its own).

## Walk-through

`/craft:test` 5a closes a demo or server left behind, measures the pages, starts the block's server and lets the
`ui-checker` judge. Then it asks. *Demo*: the window opens, one `now: … — expected: …` line per step, the film lands in
`.craft/visual/<slice-id>/demo.webm`, the server starts again and the list is printed. *Click yourself*: the list at once.
The server stops after the 5c answer.

## Decisions

- **The server runs again after a full demo, and the list is printed** (user, 2026-12-27). *Why:* `visual-demo.sh stop`
  closes window and server; a human who then wants to click something would find nothing served. It stops after 5c's answer.
- **Harness plus headless probe; no mandatory interactive check** (user, 2026-12-27). *Why:* the dialog and the visible
  window cannot be shown by command; the recap names them as unshown.
- **Two answers, no skip** (agent). *Why:* 5c asks *How was it?* right after, so the human's judgment is recorded either way;
  the epic acceptance needs `[S]` because nothing else there records it.
- **Only with a visual block** (agent). *Why:* `visual-demo.sh` takes server, login and evidence directory from it.
- **A halted demo goes back to the choice** (agent), as at the epic's end (slice-119). Never a silent skip.
- **How a demo is driven is written once** (agent), in `references/execute.md` → `demo-drive`; both callers delegate. *Why:*
  the tabu on describing a rule twice.
- **The block's server goes through `--serve`** (agent). *Why:* `visual-demo.sh start` stops only a recorded server; one the
  agent started by hand would hold the port, and the demo could not run.
- **Headless probe, 2026-12-27** (agent): `claude -p "/craft:test" --plugin-dir <repo>` in a scratch project with one page:
  measure pass (4), `ui-checker` pass (1 Light), then the choice as text with the server running; `visual-demo.sh stop`,
  5a's step 0, closed that server afterwards. *Not shown:* the click dialog, the visible window, the demo branch driven by
  a session (the helper calls it makes are shown by the harness).
- **A plain pointer to `demo-drive`, no `craft:delegates` token** (agent). *Why:* `test-workflow-status-graph.sh` binds that
  token to a table of status delegations; the pins in `test-acceptance-demo.sh` hold this one, a second description included.
- **Outside the plan: `test-visual-measure.sh`'s login fixture serves threaded** (user, 2026-12-27; a commit of its own).
  *Why:* the harness was flaky (`page_unreachable`, 1–2 of 229 red, also alone): the browser's spare connection blocked the
  one-connection `HTTPServer` from slice-121. On copies: single 3 of 4 runs red, threaded 4 of 4 green. No shipped
  behavior changes.
- **`Depends-On: []`** — slices 111–121 have landed; `demo-in-chrome` is independent.
- **Phase 5 passed by the human, hands-on** (2026-12-29) — `[W]` after an interactive `/craft:test` in the scratch project
  (`claude --plugin-dir`). Traces read afterwards: measure pass, checker pass (2 Light), `demo.webm` 17.6 s, 529 frames,
  decodes; demo state `closed`; the server started again for the demo's end, the page loaded from it, and state
  `stopped` / no answer on the port after the `[W]`. The dialog and the visible window rest on the human's `[W]`, no trace shows them.
- **The questions carry what the dialog hides** (review R1-1, 2026-12-29) — the choice names Light findings, open demo steps
  and why a demo halted or could not run; 5c after a demo names URL, steps, effect and recording. *Not shown in a live session.*
- **Stop goes by the record; a pause and `/craft:abort` stop the demo too** (review R1-3, R1-4; user approved the two files
  outside the plan).

## Commits

- `f709656` — test(visual-measure): serve the login fixture threaded
- `ed10fb2` — fix(visual-measure): stop a recorded server after the plan was edited
- `8a735a7` — feat(test): offer a demo after the visual check
- `32b8d13` — docs: record the demo in /craft:test
- `98fe3bc` — chore(plans): bump slice counter to 123

## Follow-ups

- R1-7 Light · Rethink · The Try-this steps run up to three times on the same data (ui-checker, demo, human) and nothing restores it: a one-way step may be used up, and the demo then halts visibly; the overlap dates from slice-114 — roadmap B47
