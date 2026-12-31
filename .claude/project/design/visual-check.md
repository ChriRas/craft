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
meaningless mutations. How this is mapped: `## Decided` → *Test data* (D44).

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
  repeats. *(Accepted in the Vision as "a helper makes a5 unreachable without fresh evidence"; the evidence's
  form is in `## Decided` → *Evidence*, the helper's exact format is `epic-visual-check-gate`'s.)*
- **Layout checks as a test.** A reusable check (Playwright or `agent-browser eval`): no horizontal overflow in dialogs
  and tables (`scrollWidth ≤ clientWidth`), column headers do not overlap (bounding boxes), optionally a screenshot
  comparison. Belongs in the project's tests rather than in CRAFT; CRAFT could recommend it in the stack-pack.
- **Test data in the plan.** Every step of the UX Demo Script names the data it needs; the check reports an unreachable
  step as a finding, never as a silent pass. *(Decided: `## Decided` → *Test data*.)*
- **A hard lock independent of CRAFT** (project level): a hook that refuses `git merge` into `main` without a run
  protocol. Only needed if the CRAFT lock does not suffice. *(Out of scope per the Vision.)*

## Decided (slice-112, D44 — user, 2026-12-17)

Settled one question per item with the user; the reasoning is D44 in `brainstorm-decisions.md`. Each bullet names the
epic entry that builds it. Two items came from F10's notes, not from the handover: *When* (does the interactive flow get
a check?) and *Design reference*. D44 is the decision: where a bullet here says less or differs, D44 governs. What
D44 hands on to a building slice stands under its *Not decided here*.

- **D35** — a new D44 extends D35: Phase 5 in an autopilot run is the checks by command and, for a slice with a UI, a
  browser check; D35 itself is unchanged and points to D44. *Builds it:* `slice-visual-check` — the autopilot's Phase 5
  part is `visual-check-loop` (slice-116: `/craft:test` → Subagent Mode step 0b).
- **Checker** — an agent of its own with a fresh context (working name `ui-checker`), model opus: it drives
  `agent-browser` through Bash, sees the screenshots through Read, classifies only, never fixes; the builder does not
  sign off its own work. The measurable part (overflow per width) is a helper's. *Builds it:* `slice-visual-check`.
- **When** — autopilot: per slice after the checks by command, before Phase 8; once across the epic on the epic branch
  before a5. Interactive: `/craft:test` 5a runs the same check before the human gets the demo. One helper, one agent.
  *Builds it:* `slice-visual-check` (per slice, interactive 5a — slice-114; per slice in an autopilot run, after the
  checks by command — slice-116, step 0b), `epic-visual-check-gate` (the epic check — slice-117: `/craft:execute` →
  `a4-epic-check`, after the last slice and before a5; the pages are the slices' own, carried into the epic plan by
  `visual-measure.sh --collect` as each slice lands, a3-visual; the checker walks the whole UX Demo Script).
- **UI detection** — the stack-pack declares its UI paths (views, CSS, components), matched against the slice's diff; a
  plan field names the pages to check and overrides the match; without a pack only the plan field counts; in doubt the
  slice has a UI. A slice without a UI keeps D35 alone; a backend-only project's API / end-to-end tests take the
  browser check's place. *Builds it:* `slice-visual-check` (the plan field), `stack-pack-ui-hooks` (the pack field and the
  match) — slice-120: `references/ui.md` in every pack, read and matched by `scripts/ui-paths-state.sh`;
  `visual-findings-state.sh land` holds a slice that touched a page its plan never names, `/craft:test` 5a asks. The
  human's release (`- no visible change :: <reason>`) counts only when a1 logged it before the build.
- **Evidence** — a helper writes `## Visual Evidence` into the slice plan: pages × widths (768 / 1024 / 1280 / 1920) ×
  modes (light / dark where both exist), measured overflow, findings, screenshot paths; screenshots in `.craft/visual/<id>/`, gitignored, never
  committed; the a5 digest shows one line per slice and one for the epic check. A visible layout defect is at least
  Light, an unusable page Heavy. The lock before a5 is a helper: a passed epic check newer than the epic branch's last
  commit, and no slice with a UI without its passed check. *Builds it:* `slice-visual-check` (the section),
  `epic-visual-check-gate` (the digest lines and the lock before a5) — slice-117: `visual-findings-state.sh gate`. "The
  epic branch's last commit" is the newest one touching anything outside `.claude/plans/` (plan bookkeeping changes no
  page); a slice's check is its demo block's `- Visual check:` line, which a3 writes from `land`'s reason. A finding
  in the epic check is a stop, never a self-correction: the human plans a correction slice or accepts the findings with
  `visual-findings-state.sh accept` on the epic plan (run by the human as a `!` command), which the gate counts like a
  pass while no code commit is newer (user, 2026-12-20). Two slices that name one page by different URLs, or bring
  different login / server / design lines, are a `- conflict ::` line in the epic block — doubt, never a guess.
- **Loop cap** — three rounds of check → finding → fix → check, then a stop with every round's evidence; a finding that
  comes back stops earlier, like the ping-pong breaker; overridable per project. *Builds it:* `slice-visual-check` —
  slice-116 (`visual-findings-state.sh loop`, derived from `## Visual Evidence`; a Heavy finding at the same
  `<page>@<where>` as in the round before is the one that comes back). The cap is fixed at 3 there; the per-project
  override is a follow-up (user, 2026-12-20).
- **Login** — a test account from the project's seed (local, public in the repo) is used as it stands; otherwise the
  human logs in once, headed, with `agent-browser --restore <project key>`, and agent-browser keeps the session in its
  own state directory outside the project; the check restores it through the key. CRAFT names a key, never a file — the
  check needs no guard exception, F11's rules stay as they are; `AGENT_BROWSER_ENCRYPTION_KEY` is recommended. The
  residual risk CRAFT names to the human: without the key the session lies unencrypted in the home directory, and with
  it the checker could still print the session through agent-browser's `cookies` / `storage` / `eval` — keeping it out
  of the context is `slice-visual-check`'s (D44 → *Not decided here*). The agent never reads or types a real password; F14's
  dev file is not used for this login; an expired session is a stop. This settles the tension between F10, the handover
  and F14 (revised after review R1-1: a `--state` file in `.craft/` cannot be both a guarded secret and usable by the
  check). *Builds it:* `ui-checker-login` (slice-115: restore with a required logged-in marker, `scripts/visual-login.sh`,
  the action policies, the guard rule) and `seed-login` (slice-121: `- login :: form …`, `scripts/visual-form-login.sh` — the tracked seed's account typed anew
  for every browser session; its origin checked mechanically).
- **Test data** — the planner names per demo step the data it needs; missing data is asked at the plan gate (in an
  interactive run by `/craft:plan`): generate or not, which variations, business-coherent; it goes into the project's
  seed where the stack-pack says; a step the check cannot reach is a finding, never a pass. *Builds it:*
  `test-data-coverage` (with the seed location from `stack-pack-ui-hooks`) — slice-118: a `<!-- craft:demo -->` block in
  the slice plan's `## Test Strategy`, one `- step <n> :: <action> :: data …` line per step (`none`, what exists,
  `missing: <business case>`, `seed: <business case> → <file>` with its `Seed:` sub-task; the grammar in
  `scripts/demo-steps-state.sh`); open data counts as `DEMO_OPEN` in `plan-gate-state.sh` and holds the plan gate like a
  `NEEDS-HUMAN:` line; `/craft:plan` step 3b asks; a3, `/craft:test` 5a and the `ui-checker` walk those steps. The plan
  names the seed file until `stack-pack-ui-hooks` supplies a default (user, 2026-12-20) — slice-120: the pack's `SEED=`.
- **Demo** — `agent-browser --headed --input-mode smooth`, one chat line per step ("now: …, expected: …"), the recording
  kept as `.craft/visual/<epic>/demo.webm`; Claude in Chrome only when connected and wanted. *Builds it:*
  `acceptance-demo` — slice-119: `/craft:execute` → `a5-acceptance`, between the brief (`epic-digest.sh --brief`) and the
  merge question; the master drives `scripts/visual-demo.sh` (`visual-browser.sh --demo`: the checker's allowlist plus
  the recording). A third answer skips, and the log says so (user, 2026-12-25); a step that cannot be performed halts the
  demo; without ffmpeg it runs unrecorded. `demo-in-test` — slice-122: the same choice, without a
  skip, in an interactive `/craft:test` 5a (recording `.craft/visual/<slice-id>/demo.webm`; the server runs again after the
  demo; a pause and `/craft:abort` stop window and server); `references/execute.md` → `demo-drive` describes the drive for both. `demo-in-chrome` — slice-123: at both
  choices also in the human's own Chrome while Claude in Chrome is connected (`references/execute.md` → `demo-drive-chrome`):
  unrecorded, login by the human, tab and server left open.
- **Design reference** — when the plan or rules.md names one, the checking agent puts screenshot and reference side by
  side and states the deviation in words: "matches in principle", or a finding. No pixel diff, no configured tolerance. *Builds
  it:* `slice-visual-check`.
- **Cannot run** — no browser, no server, an expired session: autopilot — a ⛔ stop with the reason and the exact
  command to go on, the slice does not land, a5 stays locked; interactive — the human gets the reason and decides. Never
  a silent skip, never a marked line instead. *Builds it:* `slice-visual-check` (per slice — slice-116: the stop
  writes `blocked` at `testing` with the escalation package; a3's lock `visual-findings-state.sh land`, which a human's
  `[W]` after the stop releases through `accept` — review R1-1), `epic-visual-check-gate`
  (before a5).

## Sources

- Claude in Chrome for Claude Code: https://code.claude.com/docs/en/chrome
- agent-browser: https://github.com/vercel-labs/agent-browser, https://agent-browser.dev/, local `agent-browser --help`
  (0.41.0)
- CRAFT: `brainstorm-decisions.md` D35; `commands/test.md` Subagent Mode 0a; `commands/execute.md` /
  `references/execute.md` autopilot a4 / a5; `agents/*.md` (`tools:`); roadmap.md → F10
- easyBeleg: sign-off of epic-010 on 2026-12-17 (screenshots and result table in that session); the agent's memory rules
  `fehler-erst-beheben` (2026-11-30) and `phase5-selbst-pruefen` (2026-11-22)
