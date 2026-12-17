# Visual check before hand-over — the autopilot checks the UI before the human does

> Design record for epic-009 (autopilot-browser-pruefung; absorbs roadmap F10). Source: a handover from an easyBeleg
> session on 2026-12-17 (sign-off of easyBeleg epic-010 "Auswertungen", autopilot, CRAFT v2.2.0) and the epic-shaping
> dialog of 2026-12-17. F10's own notes (roadmap.md → Notes per item → F10: incident of 2026-11-11, gaps, check
> catalogue, open decisions) are the second input and are not restated here.

## Finding

The autopilot presented easyBeleg epic-010 as done and asked for the merge although the UI had visible defects. Only
when the user asked the agent to click through the sign-off in a browser itself did it find them:

1. **EÜR account sheet too wide** — the column "Beleg" is visible only after horizontal scrolling; the date slides out
   on the left.
2. **SuSa overview too narrow** — the headers "HABEN" and "SALDO 31.12.2026" run together into "HABENSALDO", amounts
   stick together ("2.796,50 €12.673,50 €").
3. **One function was not checkable with the test data** — no receipt was linked to a payment, so the receipt link stayed
   untested. Nobody noticed.

Every Phase-5 check was green ("verified by command 4/4"), the code review clean.

**It is the second time.** On 2026-11-30 (easyBeleg epic-003) a PDF carried program code despite green checks, and a page
stayed empty. A memory rule of the agent came out of it ("before sign-off or the merge question: a browser run with real
test data, look at generated documents, work off the findings — green tests are not enough"). It did not prevent the
repeat.

The user: a senior developer presents an epic only when it is finished. If the agent can test the UI against frontend and
backend, it must do so before it shows the human anything — not on request.

## Causes

1. **A gap in the flow (CRAFT).** D35 replaces Phase 5 in the autopilot by checks by command (`verify-run.sh`, the
   `<!-- craft:verify -->` block); "the product feel goes to the human at the epic end" (`commands/test.md`, Subagent
   Mode 0a). Between the builder and a5 nobody compares the running UI with the plan's `Expected`: `slice-builder`
   checks by command, `code-reviewer` reads the diff, the master reads only the digest at a5. `agent-browser` is a
   required tool (`/craft:prime` checks it), but nobody uses it in the autopilot.
2. **The flow text beats the user's rule.** a5 says "print the digest, ask the merge question". The user's memory rule
   stood against it and a5 does not forbid a run before — the agent still worked the protocol literally. After a context
   compaction the summary carried only "print the a5 block, no more tool calls"; the rule was not in it. Conclusion: a
   rule in memory or in prose is no lock. It takes a step in the flow and a check that makes a5 unreachable without
   evidence (like `plan-gate-state.sh` for the plan gate).
3. **The tests check function, not rendering.** Playwright checks that columns, texts and links exist and react.
   Overlapping headers, horizontal overflow, cut-off content — nothing checks them. Exactly that class were defects 1
   and 2.
4. **Test data without a coverage check.** No step asks whether every expected function is reachable with the data
   present (defect 3).

## Decided flow (user, 2026-12-17)

Unit and backend tests keep running as today. New is the check of the UI; in a backend-only project, backend tests (API,
end to end) take its place.

1. **Check per slice.** After a slice is built: a browser test of the slice against its `Expected` (Try-this / UX Demo
   Script). A finding → back to the builder (loop), fix, check again. Only a passed browser test lets the slice land.
2. **Epic check.** When every slice has landed on the epic branch: one browser test across every function the epic
   added or changed, working together. Findings → fix (a correction slice or a loop back), check again.
3. **Only then the human.** When every check (slice, epic, backend) passed, CRAFT prepares the sign-off: compact
   information — what was done, what should be checked. Then the question: **"Shall I demo the tests to you (open the
   browser and work through everything), or do you want to click yourself?"**
   - Demo: the agent plays the scenarios visibly in the browser, the human watches "like a film".
   - Click yourself: CRAFT shows the test scenarios as a list (where to click, what should be visible).
4. **Then** the merge question, as at a5 today.

**Test data.** When the agent sees that the test data does not suffice to check a scenario, it says so ("Attention: test
data for <scenario> is missing") and asks the user whether it should generate test data and how far the variations
should go. The data must hang together as a business case (a payment with its receipt, a booking, a lock-in …), no
meaningless mutations. How this is mapped is open (below).

## Tool: `agent-browser` or Claude in Chrome?

The user's question: which is technically better for such checks? If both are equal, one suffices as the required tool.
Researched 2026-12-17.

| Criterion | `agent-browser` (CLI) | Claude in Chrome (extension + MCP) |
|---|---|---|
| Invocation | a Bash command, so from every agent with `Bash` | MCP tools `mcp__claude-in-chrome__*`; `slice-builder`, `code-reviewer`, `plan-architect` have only `Bash/Read/…` in `tools:` |
| Without a visible window | yes, headless by default; `--headed` shows the window | no: "Browser actions run in a visible Chrome window in real time." |
| Runs while the human is away | yes, own browser, own profile | needs a running Chrome with the extension signed in to the same organization; shares the window with the user |
| Several runs in parallel | yes, `--session <name>` isolates (e.g. per worktree) | not documented; one connection per chosen browser |
| The user's state | own profile, no outside influence | uses the user's profile and sign-ins. In the easyBeleg session Chrome's autofill prefilled the e-mail, typing doubled it |
| Dialogs (`alert` / `confirm`) | handled via CDP | block every further action per the docs; the human must dismiss them |
| Layout checks | `eval <js>`, `get box`, `get styles`, `diff screenshot --baseline`, `a11y` (axe-core) | JavaScript tool, screenshots, zoom |
| Evidence | `screenshot`, `record start/stop` (video .webm/.mp4 with cursor), `console`, `errors`, `network requests` | screenshots on disk, GIF recording, console |
| Demo for the human | `--headed` with `--input-mode smooth\|human` plus a video recording | visible in the user's own Chrome; they can click on afterwards |
| Prerequisites | Homebrew / npm; Apache-2.0; actively maintained (vercel-labs, last push 2026-12-16; local 0.41.0, current 0.45.x) | login via `/login` (no API key), a direct Anthropic plan, not under ZDR, not via Bedrock / Vertex / Foundry, not in WSL |

**Assessment, accepted in the epic's Vision (2026-12-17):** for the automatic checks (steps 1 and 2) `agent-browser` is
clearly better suited — usable from every subagent via Bash, headless, isolated, parallel, with video and layout tools,
no dependence on the user's browser. Claude in Chrome cannot do this in the autopilot: it needs the user's running
Chrome, a visible window and MCP tools the CRAFT agents do not have. For the demo (step 3) both suffice;
`agent-browser --headed --input-mode smooth` with a recording covers it, Claude in Chrome is more convenient there
because the user can click on in their own browser. So: **`agent-browser` stays the one required tool; Claude in Chrome
is used optionally for the demo when connected, and is never a prerequisite.** The capability claims above come from the
docs and `agent-browser --help` 0.41.0 on 2026-12-17 — re-verify against the version CRAFT pins (slice 1).

## Immediate fix: wrong install source, outdated `agent-browser`

Folded into the epic's first slice (user, 2026-12-17).

1. **Wrong install source in CRAFT.** The message "agent-browser is required. Install per upstream documentation:
   https://github.com/snadi/agent-browser" points to a repository that does not exist (GitHub API: 404, checked
   2026-12-17). The right project is **https://github.com/vercel-labs/agent-browser** (Apache-2.0, Homebrew formula
   `agent-browser`, npm package `agent-browser`, docs https://agent-browser.dev/). Sites in the working tree
   (2026-12-17): `references/prime.md` (pre-flight tool table), `scripts/prime-report.sh` (`MISSING_MSGS`),
   `scripts/test-prime-report.sh` (expected line — change with it, or the harness goes red); in the installed v2.2.0 also
   `commands/prime.md`. Proposed message: install via `brew install agent-browser` (macOS / Linux) or
   `npm install -g agent-browser`, then `agent-browser install` for the browser; source
   https://github.com/vercel-labs/agent-browser. Verify the commands against the upstream docs before writing them.
   Check README → Requirements for the same source.
2. **`agent-browser` outdated at the user's.** Installed 0.41.0 via Homebrew; current: Homebrew stable 0.45.0, npm 0.45.1
   (2026-12-17). The user updates with `brew upgrade agent-browser`, then `agent-browser --version` and
   `agent-browser doctor`. Follow-up for CRAFT: `/craft:prime` checks a minimum version once the autopilot's check rests
   on it — which features are needed (`record`, `diff screenshot`, `--session`, `--input-mode`) and from which version
   each exists.

## Further building blocks from the discussion (proposals, not decided)

- **Lock before a5.** a5 is reachable only when a helper finds evidence (a log line "epic check without finding" plus a
  screenshot / video directory newer than the last commit), like `plan-gate-state.sh`. Without such a mechanism cause 2
  repeats. *(Accepted in the Vision as "a helper makes a5 unreachable without fresh evidence"; the evidence's shape is
  open.)*
- **Layout checks as a test.** A reusable check (Playwright or `agent-browser eval`): no horizontal overflow in dialogs
  and tables (`scrollWidth ≤ clientWidth`), column headers do not overlap (bounding boxes), optionally a screenshot
  comparison. Belongs in the project's tests rather than in CRAFT; CRAFT could recommend it in the stack-pack.
- **Test data in the plan.** Every step of the UX Demo Script names the data it needs; the check reports an unreachable
  step as a finding, never as a silent pass.
- **A hard lock independent of CRAFT** (project level): a hook that refuses `git merge` into `main` without a run
  protocol. Only needed if the CRAFT lock does not suffice. *(Out of scope per the Vision.)*

## Open (to settle in the design slice, a D-entry first)

- Extend D35 or a new decision: Phase 5 in the autopilot = checks by command **and** a browser check.
- Which agent checks: `slice-builder` itself, or a checking agent of its own with fresh context (like `code-reviewer`, so
  the builder does not sign off its own work)? Model and cost per slice.
- How CRAFT knows whether a slice has a UI (the stack in `rules.md`, touched paths a stack-pack declares, a plan field).
- Where the evidence lives (screenshots, video, a table expected / actual) and how a5 shows it to the human.
- The loop cap: how often check → fix before the ping-pong breaker calls the human.
- Login during the check: a test account from the project (seed / sample configuration), never real passwords;
  `agent-browser auth` or `--state`. **Tension to resolve:** F10's notes say "login stays the human's, no credentials
  read or typed", while this handover wants an autonomous check with a project test account — and F14 (`## Dev Access`,
  `.claude/project/design/dev-access.md`) now offers a declared, human-approved dev file. Decide which applies.
- Test data: the dialog "missing — generate? which variations?", business coherence, where the seed lives, whether it
  becomes part of the project.
- Demo mode: pace, narration per step, a recording for later.
- What the autopilot does when the check cannot run (no browser, no server, no session): a stop — never a silent skip
  (the Vision fixes the direction; the exact stop is open).

## Sources

- Claude in Chrome for Claude Code: https://code.claude.com/docs/en/chrome
- agent-browser: https://github.com/vercel-labs/agent-browser, https://agent-browser.dev/, local `agent-browser --help`
  (0.41.0)
- CRAFT: `brainstorm-decisions.md` D35; `commands/test.md` Subagent Mode 0a; `commands/execute.md` /
  `references/execute.md` autopilot a4 / a5; `agents/*.md` (`tools:`); roadmap.md → F10
- easyBeleg: sign-off of epic-010 on 2026-12-17 (screenshots and result table in that session); the agent's memory rules
  `fehler-erst-beheben` (2026-11-30) and `phase5-selbst-pruefen` (2026-11-22)
