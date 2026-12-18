# Slice 113 — visual-measure

> Completed: 2026-12-18
> Commits: 9b5deee..8619216 (direct on main) · epic-009 (autopilot-browser-pruefung), entry `visual-measure` (the first of the three entries `slice-visual-check` was split into) · D44

## What

CRAFT can measure, by command, whether a page a slice changed fits its screen: `bash scripts/visual-measure.sh --project
<root> <plan>` reads the plan's `<!-- craft:visual -->` block, opens each named page at 768, 1024, 1280 and 1920 px in
light and optionally dark mode, and writes per measurement pass / fail with the offending element and a screenshot into
the plan (`## Visual Evidence`). Before, a slice could be green on every check while a table ran out of its box.

## Why

D44 splits the browser check into measuring (this slice) and judging (the later `ui-checker` agent): only what is
measurable belongs to a script — a script cannot claim "looks good". A check that cannot run reads `cannot-run`, never a
pass. Login is only `--restore <key> --restore-save never`: the helper never touches cookies or a session file, so no
secret reaches the context. The server command is judged against the user's deny / ask rules first, as in
`verify-run.sh`; the evidence directory ignores itself, so it is never dirt.

## Walk-through

The helper blanks the example regions (`example-regions.sh`) and parses the block from `## Test Strategy` — a malformed
block reads `cannot-run`. It judges the server command and every page's `agent-browser open` against the rules (and a
`file://` page against the project boundary and the secrets guard), takes agent-browser's verdict from
`check-toolchain.sh`, starts the server in its own process group and waits for the ready URL. Per page × mode × width it
sets mode and viewport, measures in the page with JavaScript (the page's width, and elements past their box that do not
scroll on purpose) once the network is idle and two readings agree, checks that URL, status, width and mode actually
hold (else `cannot-run`) and takes a screenshot. At the end it closes the browser, stops the server, appends the round
and prints `RESULT=`.

## Decisions

- **epic-009's `slice-visual-check` split into `visual-measure`, `ui-checker`, `visual-check-loop`** (user) — recorded in
  the epic plan's Decisions; this slice is the first of the three.
- **The plan field is a block in `## Test Strategy`, shaped like the verify block** (user): `<!-- craft:visual -->`,
  `- page <name> :: <url>` (one or more), optional `- modes :: light, dark` (default `light`), `- login :: restore <key>`,
  `- server :: <command> :: <ready-url>`. Widths fixed at 768 / 1024 / 1280 / 1920 (F10). No block → `RESULT=none`. The
  grammar is defined once, in the helper's header.
- **The helper starts a server only when the block names one** (user) — own process group, ready-URL wait with a
  timeout, stopped afterwards; it must stay in the foreground.
- **Login only `restore <key>`** (user), passed as `--restore <key> --restore-save never` on every call (both flags since
  agent-browser 0.31.0, so the pinned minimum 0.38.0 has them); no `cookies` / `storage` / `state` command, no session
  saved, an own `--session` per run; the human's `AGENT_BROWSER_*` settings that would save or reuse a session or drive
  their browser are not passed on. How a session under the key comes to be is `ui-checker`'s.
- **An overflow finding** (user) is the page wider than the viewport, or an element reaching past its box while it does
  not scroll on purpose (`overflow-x: auto | scroll`, `text-overflow: ellipsis` and a box hidden by design — an
  `.sr-only` label — are no finding); `<body>` is scanned; the innermost offender is named with its widest child, from
  the first deviation above 1 px.
- **Every command the plan makes the helper run is judged against the user's deny / ask rules first** — the server
  command and each `agent-browser open <url>` (D34 / D35); refused runs nothing. A `file://` page only inside the project
  and never one the secrets guard refuses to Read.
- **`.craft/visual/` lives in the `--project` checkout and ignores itself** (slice-066's pattern); screenshots per round in
  `run-<r>/`. Which checkout holds it in a parallel worktree run stays `visual-check-loop`'s.
- **The helper verifies its own setup instead of trusting a version** — URL, HTTP status (probe and navigation), width and
  mode after each switch; a redirect is recorded without its query. Pages are measured after network idle and only once
  two readings 0.3 s apart agree. A server already on its port, or gone during the run, is `cannot-run`. agent-browser
  runs with its working directory in `.craft/visual/<slice-id>/`, so a project's `./agent-browser.json` is not used.
- **An internal error or a killed run is doubt** — `RESULT=cannot-run` with exit 0 (a killed run: no `RESULT=`, which a
  caller reads as `cannot-run`); a signal ends the run through its cleanup.

## Commits

- `9b5deee` — feat(scripts): add visual-measure, the measurable half of the browser check
- `7ecf43e` — docs: wire visual-measure into the slice template, CLAUDE.md and the docs site
- `8619216` — chore(plans): bump slice counter to 114

## Follow-ups

- R1-5 Light · Rethink · an expired session that shows its login at the same URL (no redirect, or a 401 page without
  one) is measured; detecting it needs a logged-in marker in the grammar (for example agent-browser's
  `--restore-check-url/text/fn`), a decision for `ui-checker` / `visual-check-loop` where the login is designed.
- R2-8 Light · Rethink · intended clipping in an `overflow: hidden` container (a carousel track) fails at every width
  with no exemption; whether `ui-checker` dismisses it from the screenshot or the grammar gets an exemption (for example
  an ignore line per selector) is `ui-checker`'s / `visual-check-loop`'s decision.

## Verification

Phase 5 on automated evidence (rules.md → Workflow Rules): the verify block run by `verify-run.sh` (round 1 pass 5/5;
round 2, after the review fixes, pass 5/5); a demo in a scratch project (a 900 px table in a 600 px box: `RESULT=fail`,
8 of 8 findings naming `div.karte` and `table.positionen`, screenshots written, the folder invisible to git); the human
answered [W]. Phase 8: round 1 — 4 Heavy + Local (a 404 page, a foreign server on the port, late-rendered content,
`body { overflow-x: hidden }` — each reproduced as a false pass in a real browser) and 8 Light + Local fixed in-phase
(fix cap 5 exceeded by 5 small fixes, then waived by the user for R1-10 / R1-11), R1-5 a follow-up; round 2 — R1-6,
R1-9, R1-11 reopened and closed, 1 Heavy + Local (`.sr-only` labels read as overflow) and 6 Light + Local fixed, R2-8 a
follow-up. The harness ends at 77 cases, including a real agent-browser run; twelve mutants of the fixes, run by hand,
each turned a case red. Before the commit: `test-visual-measure.sh` (77 passed), `test-toolchain-check.sh` (121 passed),
`test-example-regions.sh`, `test-execute-resume-state.sh`, `test-docs-site.sh` and `claude plugin validate .` green.
