---
description: Phase 5 — hands-on user verification. Prepares a demo (5a), the user exercises the artifact (5b), structured feedback is captured (5c). Bugs trigger /craft:debug; UX issues iterate.
allowed-tools: ["Bash", "Read", "Edit", "Glob", "Task"]
---

# /craft:test — User Verification of the Slice

## Purpose

Phase 5 of the workflow. The agent has no product-feel; this is the only phase where the human exercises the artifact. Even if Phase 4 automated tests are green, Phase 5 must run before Phase 6/7/8/9.

Follow `skills/workflow/SKILL.md` Phase 5 mechanics (the three sub-steps 5a / 5b / 5c).

---

## Pre-flight

> **Ensure-primed gate** — before the checks below, if the session marker `.claude/plans/.primed` is absent, emit *"Session not primed — running /craft:prime first"*, run `/craft:prime` (it loads project context, verifies the required tools, and writes the marker), then resume this command. Silent no-op when the marker is already present. Defined in `skills/workflow/SKILL.md` → **Session Priming Gate**.

### 1. Locate active slice

<!-- craft:reads status=testing -->
- `Glob` `.claude/plans/*.md`. Expect exactly one in `Status: testing` or `implementing`. If multiple, ask the user which slice. <!-- craft:choice --> Ask it with `AskUserQuestion` (one option per slice); where the tool is not available, a numbered list as text. If none, stop with `No slice ready for testing. Run /craft:build first or /craft:plan to start a new slice.` — when the slice is `paused`, instead `Slice is paused. Resume it with /craft:continue first.`

### 2. Load slice plan

Read the slice plan. Specifically the **trigger** answer from Phase 3 — it drives the demo-setup.

### 3. Update Status

If `Status` is not `testing`, set it to `testing` and write back.

### 4. Load the declared stack-pack

`Read` the `## Personality` section of `.claude/project/rules.md`:

- If it declares a `Stack-Pack:` other than `none`, resolve the pack —
  `skills/<name>/SKILL.md` (plugin-shipped) or
  `~/.claude/craft-personalities/<name>/SKILL.md` (user-added). If found, `Read` it
  (and its `references/` files as the work needs) and emit `✓ Stack-pack loaded: <name>`.
- If a pack is declared but the file cannot be found, emit
  `⚠ Stack-pack <name> declared but not found — continuing with Senior-Developer baseline only`
  and continue.
- If no pack is declared (`none`, or no `## Personality` section), proceed on the
  Senior-Developer baseline alone — no stack-pack line.

---

## Procedure

### Sub-step 5a — Demo-Setup (Autonomy Level 1)

#### Visual check first (D44)

When the slice plan's `## Test Strategy` carries a `<!-- craft:visual -->` block, its pages are checked before the human
sees them: measured by a helper, judged by the `ui-checker` agent — the builder does not sign off its own work.
In an autopilot run, Subagent Mode step 0b runs steps 1, 3 and 4 below with no human (slice-116).
Paths below are `${CLAUDE_PLUGIN_ROOT}/scripts/…` (in CRAFT's own source repo: `scripts/…`).

0. **Close what an earlier run left** — `<d> stop`, before the measure, which refuses a port in use: `<d>` is
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/visual-demo.sh"`, each call with `--project "<project-root>" --plan "<slice-plan>"`
   (`<d> stop --project …`). It stops only what a `/craft:test` that ended early started and recorded — a demo, the block's
   server. Here and at every later `<d> stop`, `DEMO=incomplete` → print its `REASON=` for the human, and go on.
1. **Measure.** A verify check named `assets` in the plan is the pages' asset build: run its command first, so the measure
   sees the new CSS and JS (not in Subagent Mode — 0a just ran it). Then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/visual-measure.sh" --project "<project-root>" "<slice-plan>"`. Hold
   `RESULT=`, `MEASURED=`, `FINDINGS=`, `ROUND=`, `DESIGN=`, `REASON=` and `SAVE_CMD=`. `RESULT=none` → the plan has no block: go to
   *No block* below, never to step 2.
2. **The demo's server.** Start it now, after the measure ended (the measure starts and stops the block's own `server`,
   and refuses a port already in use): `bash "${CLAUDE_PLUGIN_ROOT}/scripts/visual-measure.sh" --serve start --project
   "<project-root>" "<slice-plan>"`. `SERVER=none` → the block names no server: start the project's dev server yourself
   when the pages need one. `cannot-run` → print its `REASON=`; the human starts the server. The checker walks the
   Try-this steps against it, and the human gets the same server for the demo. Derive the Try-this steps now too.
3. **Judge** — when `RESULT=` is `pass` or `fail`. Settle the checker's model first: follow `model-defaults.md` →
   **Spawn-Reachable Values** → *What a spawn site must do*, for the agent `ui-checker`. That procedure decides whether
   this project's override travels with the spawn or is dropped, leaving the agent's own `model: opus` in force; it is
   defined once, there. **If that file cannot be resolved** — neither `${CLAUDE_PLUGIN_ROOT}/model-defaults.md` nor
   `<project-root>/model-defaults.md` exists — spawn `ui-checker` with **no** `model` parameter, and emit `⚠ Could not
   read model-defaults.md — spawning ui-checker without a model; a project override, if any, was dropped.` (This
   sentence is no copy of the procedure: it is the one case the pointer cannot deliver.) Then launch `ui-checker` via
   the `Task` tool with `subagent_type: "ui-checker"`, in the foreground, with the brief its file names: the project root,
   the slice plan, the slice-ID, the run (`ROUND=`), the measure output, the block's lines, the Try-this steps, the
   plan's `## Effect` as the Expected, and its checker file `.craft/visual/<slice-id>/run-<ROUND>/checker.md`. It
   returns one `CHECKED …` line.
4. **Record.** `bash "${CLAUDE_PLUGIN_ROOT}/scripts/visual-findings-state.sh" append --project "<project-root>" --plan
   "<slice-plan>" --run <ROUND> --from <checker file>` writes the checker round under `## Visual Evidence` and prints
   `VERDICT=`, the counts and one `FINDING=` line per finding. Never write the round, the IDs or the verdict yourself.
   No `CHECKED` line, no checker file, or an `ERROR=` → the check reads `cannot-run` with that as its reason.
5. **Show it**, before the demo block, with every finding as the helper printed it (the text after `FINDING=`):

   ```
   Phase 5a — Visual check
     Measure: <RESULT> — <MEASURED> measurements, <FINDINGS> with findings (run <ROUND>)[ · <REASON>]
     Checker: <VERDICT> — <HEAVY> Heavy, <LIGHT> Light, <DISMISSED> dismissed[ · <REASON>]
     <finding>
     …
   ```

   A measure that could not run shows its line only (`Checker: not run`). A `session_…` reason — the block's login,
   its saved session missing or expired — or a checker `cannot-run` naming the login's session: print the save command
   under a `### ⚠ Your action` heading as a top-level `bash` code block, for the human to run as `! <command>` (a
   visible browser opens, they log in, the helper saves only once it sees the logged-in marker). The command is the
   measure's `SAVE_CMD=`, else the one `visual-measure.sh --login --project "<project-root>" "<slice-plan>"` prints —
   never one you compose. Then step 6 asks; after the save, `/craft:test` again. A `login_…` reason (a checker's
   `SESSION=login-…`) is the seed account's form login (`login :: form`): nothing to save — name the reason, which the
   header of `scripts/visual-form-login.sh` explains, and what fixes it: the plan's login line, the seed or the app.
6. **Decide.** `VERDICT=pass` → go on with the demo. A `fail` or a `cannot-run` (the measure's or the checker's) — the
   human decides, never a silent skip: <!-- craft:choice content --> ask it with `AskUserQuestion` — the content in the question text (the
   Heavy findings, or the reason the check could not run) — **Go on to the demo** (the findings stay recorded) /
   **Stop here** (the slice stays at `testing`; `<d> stop`, and stop a dev server you started yourself in step 2; fix, then run `/craft:test`
   again); where the tool is not available, ask as text.

**No block** (step 1 read `RESULT=none`) — did the slice change a page all the same (slice-120)? Ask
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/ui-paths-state.sh" match --project "<project-root>" --plan "<slice-plan>"`. `STATE=touched`
or `unknown` → show `⚠ This slice changed pages its plan does not name — no visual check ran:` with every `FILE=` (or the
`REASON=`, and a `RELEASE=` the plan carries), then <!-- craft:choice content --> ask with `AskUserQuestion` — the content in the question text —
**Go on without the check** / **Name the pages first** (stop here at `testing`: add a `<!-- craft:visual -->` block, then
`/craft:test` again); where the tool is not available, ask as text. Any other state, or a helper that fails (say so in
one line): go on with the demo silently. In Subagent Mode nobody is asked: a3's lock answers it.

Derive the demo invocation from the slice's recorded trigger:

| Trigger type | Demo-setup |
|---|---|
| User interaction (UI click, etc.) | Start the dev server (with a visual block, step 2's already runs). Print the URL. List the click sequence. |
| CLI invocation | Print the exact command (with arguments). Show expected stdout snippet. |
| API call | Print the curl / HTTP request. Show expected response status and shape. |
| Event (queue, webhook, cron) | Print how to trigger the event manually (e.g., `redis-cli LPUSH ...`). |
| File / data drop | Print the path to drop the input file. Show expected output file location. |
| System state change | Print how to advance the state manually (e.g., trigger the timer). |

**A plan with a demo block** (`<!-- craft:demo -->`, slice-118): its steps are the Try-this steps, in order, each with
the data it relies on — `bash "<plugin-root>/scripts/demo-steps-state.sh" <slice-plan>`'s `STEP=` lines (`<ACTION>` —
data: `<DATA>`); the table above only says how to start. A `STATE=open` or `malformed` names its `REASON=` lines above
the block, and in the question below: a step whose data is missing is one neither the human nor a demo can walk.

#### Demo or click yourself (slice-122)

Only with a visual block, and only once the check above let the slice through; without one, go straight to the
instruction block below. <!-- craft:choice content --> Ask with `AskUserQuestion` — the content in the question text —
(where the tool is not available, that content and the options as text, then wait for the answer). An open dialog hides
what was printed before it, so the question itself carries: the check's Light findings, an open demo block's `REASON=`
lines, and, when it is asked again, why the demo could not run (`REASON=`, `SAVE_CMD=`) or the step it halted at and what
showed.

- **Demo** — the agent walks the Try-this steps in a visible browser, one chat line per step, and records them.
- **Demo in my Chrome** — the same walk in a tab of the human's own Chrome, not recorded; the tab stays open to click on.
  Only when Claude in Chrome is connected — the check is `demo-drive-chrome`'s, made before the question (slice-123).
- **Click yourself** — the instruction block below, the server running.

**Demo** → read the one description of the drive,
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/reference-section.sh" "${CLAUDE_PLUGIN_ROOT}/references/execute.md" demo-drive` and
drive it as it says, with the slice plan, the Try-this steps in order and `## Effect` as what must show. Then:

- **Cannot run**, or **halted** → say so, bring the server back and ask this choice again.
  A halted demo is never a shown one.
- **Complete** → print the recording's path (or that there is none), bring the server back, print the instruction block, so
  the human can still click, and go to 5c at once.

**Demo in my Chrome** → read `demo-drive-chrome` with the same helper and drive it as it says; step 2's server serves it, so
nothing is stopped and nothing brought back. Cannot run, or halted → say so and ask this choice again. Complete → print the
instruction block and the tab's URL and go to 5c at once, `not recorded` in place of the recording's path.

**Bring the server back** — `<d> stop` ended only a server the helper started: run step 2's `--serve start` again.
`SERVER=none` → the dev server you started in step 2, if any, still runs: start no second one. `cannot-run` with
`server_port_in_use` → the human's own server answers there: go on. Any other `cannot-run` → print its `REASON=`; the human
starts the server. A demo starts the block's server itself: one refused with `server:server_port_in_use` can run only after
the human stopped theirs, one refused with `refused:server` not at all — say so in the question.

**Click yourself** → print the instruction block and wait.

Emit a clear instruction block:

```
Phase 5a — Demo Setup

Trigger: <slice's recorded trigger, verbatim>

Try this:
  1. <step>
  2. <step>
  3. <step>

Expected observable effect:
  <slice's recorded effect, verbatim>
```

Then **wait** for the user to do it (after a complete demo: go to 5c at once).

### Sub-step 5b — User Exercise

Do nothing. The user exercises the artifact. The agent may answer specific questions ("how do I reset the DB?") but does not iterate the artifact during 5b.

### Sub-step 5c — Feedback-Capture (Autonomy Level 0)

When the user comes back, ask the structured prompt below.

<!-- craft:choice content --> Ask it with `AskUserQuestion` (one question, three options: label = the letter and its meaning, description = the next step) — after a complete demo with the content in the question text: the page's URL, the Try-this steps, the expected effect and the recording's path, because the dialog hides the block printed just before; where the tool is not available (Subagent Mode, headless `claude -p`), render it as text with its full legend — each letter, its meaning, its next step — every time it appears. Capture the chosen option.

```
How was it?
  [W] Works as expected → Phase 6
  [B] Found a bug      → enter /craft:debug
  [U] UX issue         → describe what should differ, then iterate
```

**With a visual block, stop the server first**, whichever option was chosen: `<d> stop` (5a step 0), and a dev server you
started yourself in 5a step 2. Then act on the answer.

#### If `[W]` Works

<!-- craft:writes status=review -->
- Update `Status: review` in the slice plan.
- **Record the acceptance** (review R1-1) — only here, where a human chose `[W]`; Subagent Mode, whose 0a / 0b write
  this status too, never runs it: `bash "<plugin-root>/scripts/visual-findings-state.sh" accept --project
  "<project-root>" --plan <slice-plan>`. A plan without a visual block gets nothing (`ACCEPT=none`), unless its
  slice is held for touched pages (slice-120: `ACCEPT=written`, the way out of a3's lock); with a block, the helper records your `[W]`, so an autopilot run's a3 lands the slice on it although its last check did not pass. An
  exit other than 0, or no `ACCEPT=` line: say so in place of the `✓` line — the acceptance is not recorded, and an
  autopilot run's a3 would block the slice again.
- Emit: `✓ Phase 5 passed. Recommended next: /craft:recap.`
- Stop.

#### If `[B]` Bug

- Append a bug entry to the slice plan's `## Bugs` section with the user's description.
- Tell the user:

  ```
  Bug recorded. Entering /craft:debug mode — we will agree on a verification protocol before any fix attempt.
  ```

- Invoke `/craft:debug` (or instruct the user to run it).

#### If `[U]` UX issue

Ask the user directly:

> What exactly should be different? Be concrete (color, position, wording, behavior).

Wait for the answer — do not interpret. Once the answer is captured, ask:

> Iterate now (one short fix + re-demo), or close the slice with the current behavior and revisit later (new slice)?

<!-- craft:choice --> Ask it with `AskUserQuestion` (two options: iterate now, close and revisit); where the tool is not available, render both options as text.

If iterate: go back to `/craft:build` for a focused fix, then return here for 5a / 5c. Loop until `[W]`.

If close-and-revisit: capture the UX issue in `## Decisions Made During This Slice` for Phase 9 promotion consideration, then proceed to `/craft:recap`.

---

## Output Format

#### After 5a (demo setup emitted, awaiting user)

```
Phase 5a — Demo Setup ready. Awaiting your exercise.
[after a demo: Demo shown — recording .craft/visual/<slice-id>/demo.webm. The server runs until you answer.]
```

#### After 5c W

```
✓ Phase 5 passed. Status: review.
Recommended next: /craft:recap
```

#### After 5c B

```
⚠ Bug captured: <one-line>
Entering /craft:debug — agree on a verification protocol before fix attempts.
Recommended next: /craft:debug "<bug-description>"
```

#### After 5c U → iterate

```
Iteration noted: <user's exact requested change>
Resuming Phase 4 for a focused fix.
Recommended next: /craft:build
```

---

## Error Handling

| Situation | Behavior |
|---|---|
| No `Status: implementing` or `testing` slice found | Stop, recommend `/craft:build` or `/craft:plan` — for a `paused` slice `/craft:continue` (Pre-flight step 1). |
| User reports "kind of works, but…" without picking W/B/U | Re-ask, requiring one of the three options. Do not interpret vague answers. |
| Demo-setup cannot be derived (trigger field empty in plan) | Tell user the slice plan is missing the Trigger answer; recommend re-running `/craft:plan` to repair, or ask the user inline. |
| User wants to skip Phase 5 because "tests are green" | Refuse politely: *"Phase 5 cannot be skipped — automated tests don't capture product feel. Take 60 seconds to run the demo."* |

---

## Auto Flow (the interactive end)

<!-- craft:flow -->
At the end of an interactive run, after the closing output above, run the **Auto flow** step of `skills/workflow/SKILL.md`
(*Auto flow* — where it applies, the `--from` value of this command, how to act on the verdict): ask
`${CLAUDE_PLUGIN_ROOT}/scripts/flow-state.sh` (in CRAFT's own source repo: `scripts/flow-state.sh`) and act on its
`NEXT=` / `STOP=` only.

<!-- craft:pause-word --> **A message that is only a pause word** (*The pause request*, `skills/workflow/SKILL.md`) that reaches you while this command runs — in auto and manual flow alike, whether or not the hook fired — makes you do four things in this order: run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pause-request.sh" request --project "<project-root>"` first (in CRAFT's own source repo: `scripts/pause-request.sh`), finish the running step, run `/craft:handoff`, then `/craft:pause`.

With a visual block, the running step ends with `<d> stop` (5a step 0) and the end of a dev server you started yourself:
a paused slice leaves no window and no server behind.

## Subagent Mode (when called by `/craft:execute`)

When invoked by the `slice-builder` subagent during an autonomous `/craft:execute` run, the human cannot perform sub-step 5b in real time. The subagent therefore takes this path instead — it never offers *Demo or click yourself*; an autopilot run's demo comes at the epic's end (`/craft:execute` → `a5-acceptance`):

<!-- craft:choice none -->

0. Verify the slice plan is at `Status: testing` (set by `/craft:build` on clean Phase-4 completion). If any other status, <!-- craft:handoff status=failure plan=- --> write `.craft/handoff.md` with `Status: failure` and a one-line note "Out-of-band slice state — expected `testing`, found `<X>`" and stop. This catches a slipped Phase-4 transition before it pollutes Phase 5.
0a. **In an autopilot run** (the spawn says so — `agents/slice-builder.md` → *In an autopilot run*) Phase 5 is verified
   by command, not by a human (D35). From the project root run
   `bash "<plugin-root>/scripts/verify-run.sh" --project "<project-root>" <slice-plan>` — it judges every check command
   against the user's deny / ask rules, runs the checks of the plan's `<!-- craft:verify -->` block and writes the
   evidence round into `## Verification Evidence` itself; never write or edit that section yourself.
   - `RESULT=pass` → run **0b** (the visual check) first. Only when 0b passes is Phase 5 passed: write the status a
     `[W]` writes, `Status: review` (Sub-step 5c → *If `[W]` Works* holds the one write of this transition), and return
     to the builder — no pause, no handoff, steps 1–4 do not run.
   - `RESULT=fail` with a non-empty `FAILED=` (a check failed or timed out) → run `skills/debug/SKILL.md` →
     **Autonomous Mode** on the failed check(s) first (slice-053): its attempts are judged by further `verify-run.sh`
     runs, and a round reading `pass` is this step's `RESULT=pass` above. Only its end stop continues below, with its
     escalation package in the Pause Note next to the round line.
   - `RESULT=fail` with `REASON=malformed:…` (and `FAILED=-`), `refused` or `none`, or no `RESULT=` line → the verification does not replace
     the human: continue with steps 1–4 below (the `awaiting-test` stop). Name the round in the Pause Note and in the handoff block, one
     line, naming the last round (after a debug loop, its last attempt's): *"Verification: `RESULT=<r>` (round `<ROUND>` in `## Verification Evidence`; `<FAILED>` or `<REASON>`)."* —
     or, when `ROUND=-` or no `RESULT=` line came back, *"Verification: no round written — `<REASON>`, or the exit code
     and the first stderr line."*
   Outside an autopilot run, skip 0a.
0b. **The visual check — autopilot run only, after 0a's pass** (D44, slice-116). The builder does not sign off its own
   page: it runs Sub-step 5a's *Visual check first* with no human, its steps 1, 3 and 4 as written there (measure,
   judge with the `ui-checker` agent, record), and with these differences:
   - **First, a server left behind.** `bash "<plugin-root>/scripts/visual-measure.sh" --serve stop --project
     "<project-root>" <slice-plan>` — it stops only a server an interrupted earlier 0b started and recorded, nothing
     else (`SERVER=none` or `stopped` → go on; `cannot-run` → the stop below, with its `REASON=` and `PGID=`).
   - **Measure** (5a step 1). `RESULT=none` → the plan has no visual block: 0b passes. A measure that could not run
     (`cannot-run`, or no `RESULT=`) → the stop below, with its `REASON=` (and `SAVE_CMD=`).
   - **The server** (in place of 5a step 2). After the measure, start the block's server for the checker:
     `bash "<plugin-root>/scripts/visual-measure.sh" --serve start --project "<project-root>" <slice-plan>` — never a
     command of your own. `SERVER=started` or `none` → go on. `cannot-run` → the stop below, with its `REASON=`. Derive the
     Try-this steps from the trigger now (the Demo-Setup table below).
   - **Judge, then record** (5a steps 3 and 4). Then, whatever the checker returned, run
     `bash "<plugin-root>/scripts/visual-measure.sh" --serve stop --project "<project-root>" <slice-plan>`; a stop that
     reads `cannot-run` is the stop below too (a server may be left running — name its `PGID=`). Steps 5 and 6 do not
     run: there is no human to show or ask.
   - **`VERDICT=pass`** → 0b passes. **`VERDICT=fail` with `HEAVY=0`** — the checker's doubt, a malformed line or a
     measured overflow it left unanswered: there is nothing to build → read the loop (its `CHECKS=` for the package),
     then the stop below, with its `REASON=`.
     **`VERDICT=fail` with Heavy findings** → read the loop:
     `bash "<plugin-root>/scripts/visual-findings-state.sh" loop --project "<project-root>" --plan <slice-plan>` — the
     rounds are derived from `## Visual Evidence`, never counted by you.
     - `TRIP=-` → **loop back to Phase 4.** Append to `## Sub-Tasks`, below the existing items, one unchecked item per
       Heavy finding of the round: `- [ ] Visual <V-ID> — <page> · <where> · <deviation>` (the `FINDING=` line's
       fields). Append to `## Decisions Made During This Slice`: `**Visual check <CHECK> → loop-back to Phase 4**
       (<ISO date>) — <HEAVY> Heavy finding(s), round <ROUNDS> of <CAP>; the autopilot rule (D44 → Loop cap).`
       <!-- craft:writes status=implementing --> Write `Status: implementing` and return to the builder: it builds the
       new sub-tasks, and Phase 5 runs again from 0a.
     - `TRIP=cap` or `TRIP=returning` → the stop below, with the trip as its reason.
   - **The stop** — a check that cannot run, a tripped loop, or a fail with nothing to build. The slice does not land;
     never a skip, never a pass.
     <!-- craft:writes status=blocked --> Set `Status: blocked` and write the rest of the blocked state exactly as
     `agents/slice-builder.md` → **Write the blocked state** defines it, with `Blocked-status: testing`,
     `Blocked-on: visual check — <the trip: cap | returning <RETURNING> — or fail: <REASON> — or cannot-run: <REASON>>`
     and `Blocker-type: decision` for a trip or a fail, `access` for a `session_…`, `login_…` or `refused:…` reason, `external` for
     any other. Its `## Blocker` is
     the **escalation package — at most 15 lines**: *what's missing* — the last round's Heavy findings (`FINDING=`
     lines) and the returning places, or the fail's or cannot-run's `REASON=`; *what was tried* — every counted round
     (`CHECKS=`), one line each with its check, run and Heavy count; *what "unblocked" looks like* — the exact command to
     go on: a `SAVE_CMD=` as printed (the human runs it as `! <command>`), never one you compose; otherwise what the
     human fixes, then `/craft:unblock` (back to `testing`) and `/craft:execute <epic-NNN> --autopilot`, which checks
     once more — or `/craft:test` after the unblock, where the human judges the check and a `[W]` (recorded there as
     the acceptance) lands the slice. Then
     write that section's `awaiting-block-decision` handoff and stop.
1. Prepare 5a (Demo-Setup) — derive the trigger / try-this / expected-effect block, write nothing yet. If it cannot be prepared, take the blocker path below instead, with no pause.
2. <!-- craft:writes status=paused --> Update the slice plan's `Status: paused` with the pause record (`skills/workflow/SKILL.md` → **Pause record**) and append a Pause Note: *"Awaiting human Phase-5 exercise (subagent-invoked)."*
3. <!-- craft:handoff status=awaiting-test plan=paused --> Write the 5a block to `.craft/handoff.md` inside the slice worktree with `Status: awaiting-test` and the record's `Paused-since` as its `Episode:`.
4. Return control to the orchestrator. The orchestrator surfaces the handoff in the final "epic partially complete" block; the user resumes the slice via `/craft:checkout <slice-id>` + `/craft:continue` after exercising the artifact.

The subagent does **not** fabricate the W/B/U answer — sub-step 5c always requires a human. Steps 0a and 0b are no W/B/U
answer: they write `review` only on the helpers' pass (`verify-run.sh`, D35; `visual-findings-state.sh` on the
`ui-checker`'s round, D44), and the product feel goes to the human at the epic end.

If 5a cannot even be prepared because a prerequisite is missing — classically, the artifact cannot be exercised because deployment infrastructure does not exist yet — that is a **blocker**, not an `awaiting-test` pause. The subagent follows the slice-builder's **Blocker detection & escalation** instead: classify the blocker, write the first-class `blocked` state (`Blocked-status: testing`), write `.craft/handoff.md` with `Status: awaiting-block-decision`, and stop — rather than writing the `awaiting-test` handoff for an artifact that cannot be run.

---

## What This Command Does NOT Do

- It does **not** modify code. UX iterations bounce back to `/craft:build`.
- It does **not** make the W/B/U decision for the user.
- It does **not** auto-interpret UX feedback. Always asks the user to be specific.
- It does **not** invoke `/craft:debug` automatically — it recommends, the user types.
