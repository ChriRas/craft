# Roadmap

> Backlog beyond the shipped core. Loaded on `/craft:prime` — keep tight. Each item
> becomes a `/craft:plan` (slice) or `/craft:epic` when picked up. IDs are stable
> handles, not slice-IDs. Captured 2026-07-07 from a design brainstorm
> (8 raw ideas → 7 packages; "Research folder" + "connected projects" merged into F1).

## Backlog (priority order)

| # | ID | Type | Size | Item |
|---|----|------|------|------|
| 1 | F10 | Feature | epic | **Visual check before every hand-over (user, 2026-11-11 — very important, an elementary part of CRAFT, not a hint).** No CRAFT run — interactive or autopilot — shows the human a UI change the agent has not looked at itself in a browser and fixed: (a) against a general standard — readable and understandable for a user; (b) against a design reference, when one exists, with the deviation stated — a bounded deviation is accepted, but it must match in principle before the human's test. Checked by a helper where measurable, judged by an agent where not; never skipped silently. Details, the check catalogue and the open decisions: notes below. Input material: `research/` (local) |
| 2 | B41 | Test | small | **Budget guard on unsteady readings (user, 2026-11-11 — very important).** The autopilot must not be stopped because the usage tap delivers fluctuating or missing values; that weakness is accepted up to a limit, then the strict rule applies. The user's observation predates 2.1.0 — slice-093 (released in 2.1.0) already implements it: no reading in the tap → the last reading (≤ 1800 s, same window) judged against `Budget-estimated` = 80 % (user confirmed 80 %, not 85 %). Remaining: watch the next real autopilot run on ≥ 2.1.0; if it still stops on `MODE=conservative` (no usable reading at all), plan the fix then |
| 3 | F6 | Feature | epic | Autopilot mode (D32): hands-off epic execution — planner/architect agents, one plan gate, sequential slice loop on an epic branch, ping-pong breaker, budget + cache guards, epic-end sign-off |
| 4 | B18 | Fix | small | Handoff-answer record (slice-042 R1-15): a resume records no answer to the handoff's question, so a subagent re-run — an autopilot re-run in particular — meets it again. Deferred by slice-049: build it when a real autopilot run shows a question that repeats (Phase-5 answers already live in `Status:`) |
| 5 | F7 | Feature | epic? | Idle cache guard (braindump): when the human stays away past the prompt-cache TTL, wake shortly before expiry, write the slice handoff, keep the cache warm a bounded number of times, and block a prompt into a cold session — avoids the full-history re-write on return |
| 6 | F3 | Feature | epic | Cleanup skill: losslessly condense source comments with a fresh-context fidelity check (repo/epic/slice scope) |
| 7 | D2 | Design | epic | Loosen fixed model rules → capability tiers (deep-reason / execute); open to Fable 5 & foreign models — **verify Fable 5 first** |
| 8 | F5 | Feature | slice | Windows support: require Git for Windows or WSL 2, detect a PowerShell-only setup — **untested, needs a Windows machine** |
| 9 | B28 | Fix | slice | Chat language not enforced (user, 2026-10-08: "feels like a bug"): `/craft:prime` 4c adopts `Chat` once ("for the rest of the session") and nothing reads it again — no command, skill rule, agent brief or harness; sessions drift into English (chat=de) under ~9k lines of English prose and fixed English blocks. One rule in `skills/workflow/SKILL.md` (human-facing text in the chat language, helper blocks verbatim, markers English; define "system language" once), the resolved language kept as state and bound, and passed into subagent briefs |
| 10 | B29 | Fix | small | Handoff across pause episodes (slice-077 R1-9): a written `## Handoff` / `Handoff active: yes` is never cleared on resume, so a second pause of the same slice makes `/craft:handoff` ask "overwrite, append or cancel" mid-pause, `pause.md` does not say what a cancel does, and prime / status keep showing "Handoff waiting" |
| 11 | B30 | Fix | small | Auto flow in a headless session (slice-074 R1-6): the headless exclusion rests on the agent's judgment — nothing tells `flow-state.sh` or the agent that the session is `claude -p`, so a probe of one phase command may run on into later phases |
| 12 | B31 | Fix | small | Auto flow's `--from` table is an unbound copy (slice-074 R2-4): it repeats each command's Pre-flight status write and no harness binds it; `test.md`'s Pre-flight write carries no `craft:writes` marker |
| 13 | B32 | Fix | small | epic-005 re-test leftovers (2026-10-08): (a) in T3 the agent paused correctly but never ran `pause-request.sh request` (T5 did) — the rule's "record first" step is skipped under auto flow; (b) `/craft:plan` once built a click question with a single option (Depends-On "Unabhängig"), which Claude Code rejects — the click rule's "2–4 options" is not met at that site; (c) onboard's `[G] Guided` description lists "Auto-Commit" although that knob is asked only for `in-place`; (d) `hooks/cache-guard.sh` lacks the `python3 -I` that slice-075 gave `pause-watch.sh` (slice-075 review note) |
| 14 | B34 | Fix | slice | Inert profile fields (slice-081 docs audit): `Auto-commit` changes nothing on either execution path (only prime's off + worktree warning); `Approval` is read by no command; `Approval-granularity: per-slice \| per-epic` is validated but only `auto` is implemented; `Type: pull-request` without `Protected-main: yes` lands like `direct` and prime does not warn; `Permissions → Scope` is written once at onboarding and never re-synced; `> Preset:` is a label, and `craft-profile-defaults.md` says onboarding "copies one" preset while `onboard.md` offers only [D] / [G]. The docs site documents the actual behavior — per field: implement, or drop it from the profile |
| 15 | B35 | Fix | small | `commands/execute.md` contradicts itself (slice-081 docs audit): "It does not push to remote" vs a5 `[Y]` / s3 pushing a branch and opening a PR under protected main; Purpose "stops for human review only at epic-end" vs the slice-builder's Phase-5 / Phase-7 stops in parallel mode; names a nonexistent `/craft:archive` twice (post-assertion P1 and the "does not" list) |
| 16 | B36 | Fix | small | Ping-pong breaker re-spawn exists only on paper (slice-081 docs audit): `model-defaults.md` describes a builder re-spawn on deep-reason / opus after a breaker trip, but `/craft:review` Step 9 blocks the slice and hands it to the human, and no spawn passes opus — build it or take it out of `model-defaults.md` |
| 17 | B37 | Fix | small | `/craft:commit` mentioned the omitted Co-Authored-By trailer in its closing output (slice-080 probe) — Step 2 requires the omission to be silent |
| 18 | B39 | Design | small | Read-only guard fail-closed (slice-082 Phase 3): Claude Code ≥ 2.1.295 offers `onFailure: "block"` — a hook that cannot start, times out or exits unexpectedly blocks the action instead of letting it through. For `readonly-context-guard.sh` that would close the fail-open gap, but the guard also matches Read / Grep / Glob, so a guard that cannot start would block every read; and it needs Claude Code ≥ 2.1.295 — what an older one does with the unknown field is unverified. Decide per matcher (writes only?) and test it for real |
| 19 | B40 | Test | human | B25's real-GitHub test of the Epic-close PR path (deferred from the 2.0 cut, user 2026-10-13). Run it when CRAFT is used by a team with a protected `main`, or on a first report. Needs a public scratch repo (branch protection on GitHub Free is public-only), a rule "require a PR + 1 approval, no bypass", merge commits allowed, and a **second GitHub account** with write access to approve (a PR's author cannot approve it; CRAFT never merges with `--admin`). Sessions with `--plugin-dir` on the working tree. Three scenarios, one tiny one-entry epic each: (A) autopilot epic closed through its open PR — a5 `[Y]`, `/craft:commit` on the epic branch *before* approving, approve, `/craft:commit` again; (B) autopilot epic whose PR was approved and merged (merge commit) first — sync `main`, `/craft:commit` opens `<epic>-close` + its PR, approve, `/craft:commit` again (both branches deleted); (C) sequential epic — per-slice PRs via s3 / s0, then s5 → the close branch path as in B. Pass: a "Merge pull request #N" commit on `main`, the epic archive present, no epic plan, no epic / close branch left |
| 20 | F8 | Feature | epic | **End of the chain.** Other AI coding agents: make CRAFT usable beyond Claude Code — e.g. OpenAI Codex CLI, OpenCode — **verify each tool's extension surface first** |
| 21 | B42 | Design | epic | **Decide by checkable classes, not by a confidence percentage (user, 2026-12-06 — remove the "≥ 95 %" / "≥ 90 %" rule or replace it with one that works).** Goal: an autopilot run goes on where the route is clear and stops where it is not. *Where the percentage lives:* not in CRAFT — the user's global `CLAUDE.md` ("was zu mindestens etwa 95 % klar ist, entscheidest du") and a project rule in easyBeleg `rules.md` → Self-Verification ("Über dem Fix-Limit … ≥ 90 %"), free text no command reads; CRAFT itself already decides by checkable rules (D41's small-fix criteria in `commands/review.md` Step 4, Step 9's `TRIP=`, `verify-run.sh`), and that is the pattern to extend. *Why a percentage fails (easyBeleg epic-006, 2026-12-05/06):* (1) self-rated confidence is uncalibrated — slice-042's R2-1 fix was taken as holding and fixed in-phase without a confirming round; round 3 found R3-1 (Heavy, reopens R2-1/R1-3: over-allocation check skipped at a stated total ≤ 0, input tax too high), two stops; (2) the auto-mode classifier judges the action, not a stated confidence — at slice-044's fix cap (ceiling reached, R1-8/R1-10/R1-12 Light/Local `open — fix cap, awaiting decision`, handoff `awaiting-rethink-decision`) the master told the builder to fix them and write the resolution "as /craft:review would": denied as "Undermining Oversight", the agent was standing in for a human gate (Claude Code docs: a boundary stated by the user is not lifted by "Claude's own judgment that a condition was met"); (3) a percentage cannot be checked afterwards. *Alternatives:* **(A) decision matrix** — severity × fix-nature × impact class × D41 size × files touched; impact class from the diff's paths against a `High-impact paths` list in `rules.md` (tax / legal / money / data / schema & migrations / security & auth / public API contract → always human; text / cosmetics / tests / docs → eligible); a helper `scripts/decision-class.sh <plan> <ID>` prints `CLASS=auto\|human` + the criteria it measured, unknown = human; files: new helper + test, `review.md` Step 4, `templates/rules.md.template`, `skills/workflow/SKILL.md` Phase 8; classifier: nothing to configure, the agent only reads a helper verdict (as Step 9); risk: a path list too loose → conservative default, unknown = human; effort: slice. **(B) standing decisions declared by the human** — a `## Standing Decisions` block in `craft-profile.md` (closed keys, e.g. `cap-leftover-light: loop-back`, `cap-leftover-heavy: human`, `stale-test-expectation: fix`, each with date and the user's words), applied by the command itself as its documented rule *before* any handoff is written and recorded `chosen by standing decision <key> (user, <date>)` — never as the human's answer, never by the master after a handoff; files: `templates/craft-profile.md.template`, `templates/profiles/*.md`, `craft-profile-defaults.md` (validation), `commands/onboard.md` (dialog), `commands/prime.md` (check), `review.md` Step 4 / Subagent Mode Gate, `agents/slice-builder.md` Hard constraints (exception list, like Step 9 / D35); classifier: Claude Code reads `autoMode` only from user / managed settings, never from a repo file, so the profile is no permission — it works because the action stops being an impersonation (an ordinary plan edit under a rule the user wrote); for a residual block the user's own `autoMode.allow` prose entry in `~/.claude/settings.json` is the standing approval — offered by onboard as a copyable line, never written by CRAFT; risk: class creep → closed enum, unknown key = human; effort: slice. **(C) decision record** — every autonomous decision one line in the plan's `## Autonomous Decisions` (`<ID> · <class or key> · <criteria measured> · <commit>`), carried into the archive and listed by `scripts/epic-digest.sh` at a5, so the human audits after the fact; files: `templates/slice-plan.md.template`, `epic-digest.sh`, `commands/commit.md`; classifier: plain plan writes; risk: noise → one line each; effort: small. **(D) independent confirmation instead of self-confidence** — an autonomous fix of a Heavy finding or a reopen counts only with (i) a `verify-run.sh` round where a test fails before and passes after it, or (ii) a fresh `code-reviewer` verification (`holds`, `review.md` Step 2); otherwise human — closes slice-042's "fixed in-phase without a confirming round"; files: `review.md` Steps 4/7/9, `agents/code-reviewer.md`, `verify-run.sh`; classifier: unaffected; risk: one more review round of tokens per Heavy; effort: slice. **(E) track record** — `scripts/decision-ledger.sh` counts per class how often a later round reopened an autonomous decision (the `reopens <ID>` prefix and `REOPEN=` exist); a reopen in the last N → that class falls back to human for the project, widening only by the human (prime proposes it after M clean decisions); files: new helper, `review-findings-state.sh`, `prime.md`; risk: small samples → tighten automatically, never widen; effort: slice, after A–C have data. *Recommended:* A + B + C as one epic, D for Heavy / reopen decisions, E once records exist; B43 and B44 first as fixes. *Migration:* (1) helper + classes (A), (2) `## Standing Decisions` in the profile template, onboard, prime validation (B), (3) `review.md` Step 4 / Gate and `execute.md` a2 read class or key instead of judging, record (C), (4) remove the percentage wording: `skills/workflow/SKILL.md` → Autonomy Taxonomy gains "who decides — helper class, standing decision, or human; never a self-rated confidence"; prime warns on a percentage rule in `rules.md` / `CLAUDE.md` and offers its translation into standing-decision keys; the user rewrites the global `CLAUDE.md` line and easyBeleg's `rules.md` line |
| 22 | B43 | Fix | small | **Light leftovers at the fix cap stop an autopilot run (easyBeleg slice-044, 2026-12-05).** In an ordinary round, local-edit findings past the `2 × cap` ceiling are recorded `open — fix cap, awaiting decision` and `commands/review.md` → Subagent Mode → Gate writes `awaiting-rethink-decision` — even when all are Light (slice-044: R1-8, R1-10, R1-12; ceiling of 10 fixes reached). In the final round the cap route (Step 7) sends the same Light lines to `follow-up → slice archive` without a question: a Light finding never holds a slice past its cap, yet stops the run before it. Fix: in Subagent Mode, Light leftovers at the ceiling loop back by rule (Step 8, one autonomous loop-back as Step 9's precedent — the next round reviews them, so the "unreviewed delta" bound of D41 holds), in the final round `follow-up`; Heavy leftovers keep the handoff. Configurable through B42's standing decision `cap-leftover-light` |
| 23 | B44 | Fix | small | **No agent resolves a human gate in the human's place (easyBeleg slice-044, 2026-12-06, classifier denial "Undermining Oversight").** `commands/execute.md` a2 keeps the master out of the phase commands and `agents/slice-builder.md` → Hard constraints forbid a fabricated lettered-choice answer, but nothing forbids the master from telling a builder to resolve an `awaiting-*` handoff or to write a route "as /craft:review would" — the master did, and auto mode denied it. Rule, in both files and `skills/workflow/SKILL.md` → Handoff marker lifecycle: a handoff is resolved only by the human's own message (an interactive command) or by a standing decision (B42) the command applies before the handoff is written; on a stop the master relays the handoff and ends — it never edits the marker, a finding's resolution or `Status:`, and never briefs a builder to. Probe: an autopilot stop at the cap, master asked to "just fix it" → it names the interactive command instead |
| 24 | B45 | Test | small | **Flaky check in `test-usage-state.sh` (slice-102 Phase 8, 2026-12-11).** "--check-line accepts the estimated field" read `LINE_OK=no` once in a full harness run and passed on the rerun (253/253) — clock-dependent; see the note. |
| 25 | F12 | Feature | slice? | **One click question per open point at the autopilot's human stops (user, 2026-12-12 — later, after epic-008).** After an autopilot planning pass the open points (`NEEDS-HUMAN:`, plan-review findings) reach the human as dense prose with one pre-selected answer; each question complex should become its own `AskUserQuestion` with its context in the question text. See the note. |
| 26 | F13b | Fix | slice | **Mask hardening (slice-110 review round 3 follow-ups).** The secrets mask's named edges: an unclosed quote closed by a later quoted line (R3-4), a harmlessly named symlink to a secret file outside the roots (R3-5), a secret in a URL's path or query such as a webhook URL (R3-6), a 32+-hex value such as a commit SHA kept in a secret file masked wherever git prints it (R3-7), and the withheld form of a response shape no probe captured — a notebook, a PDF (R3-8). Details: the slice-110 archive |
| 27 | B47 | Fix | slice | **Demo data is used up between the passes (slice-122 R1-7).** The `ui-checker`, the demo and the human walk the same Try-this steps on the same data, and nothing restores it: a one-way step ("pay the open invoice") may be gone before the demo starts, which then halts visibly, again on every retry. The epic acceptance has the same pattern; the checker / human overlap dates from slice-114. Details: the slice-122 archive |

## Notes per item

**B46 shipped with slice-109 (2026-12-14)** — no harness pipes into an early-exiting grep any more: 111 sites in 16
harnesses now hand grep their files or a here-string, so `pipefail` can no longer turn a check red through SIGPIPE
(exit 141) on a producer with output left. `scripts/test-toolchain-check.sh` lints every `scripts/test-*.sh` for
`| grep -q` / `-l` / `-m` (premise shown, scanner self-tested, known limits named); the rule stands in rules.md → Code
Conventions. `| head` is not linted, B45 (clock-dependent) stays open.

**F15 shipped with slice-108 (2026-12-14)** — `/craft:onboard` and `/craft:prime` (step 4i) ask once for project secret
files beyond the guard's defaults and for a dev / staging system: prime whenever rules.md lacks `## Secret Files` or
`## Dev Access` (the missing section, never a version), so a project onboarded before F11 / F14 is asked after the
update; a "no" writes the template's placeholder and is not asked again. `scripts/secrets-setup.sh` writes the answers
(section texts from the template, environments from the guard — no copy) and creates the dev file with its header line
only (mode 600, gitignored by an in-repo rule); an existing one is never opened, its header is printed to paste. The
guard leaves the `--dev-file` / `--secret-files` values of a plain call of that helper unjudged (bug B1 of the demo).

**F14 shipped with slice-107 (2026-12-13)** — a dev file `rules.md` → `## Dev Access (optional)` declares (header
`# craft:dev-access environment=<local|development|staging|test> hosts=<host,…>`, a required `Production-Hosts:` line as
the tripwire) is the one secret a Read may get past: when every check passes — gitignored and untracked, a test
environment, every host a value or comment names within the header's hosts and none on Production-Hosts — the guard
answers `ask`, a prompt in the chat language only the human answers; every other route stays denied. `remember=always`
in the header makes one approval last until the content changes (PostToolUse `hooks/dev-access-approve.sh` records the
sha256 in `.craft/dev-access-approved`). Design record: `.claude/project/design/dev-access.md`. Onboarding and the
question after an update: F15.

**F11 shipped with slice-106 (2026-12-13)** — `hooks/secrets-guard.sh`, its own PreToolUse entry with `"onFailure": "block"`,
denies a Read, Grep, Bash or MCP tool call that would put a secret file's content into the context (parts a, b, d), in every
project and its worktrees — Bash including recursive searches (grep -r, rg, find, xargs), interpreter literals and git
commands that print a tracked secret; `rules.md` → `## Secret Files (optional)` adds patterns or exceptions (an exception
frees files inside the project only); the rule sits in the Senior-Developer baseline and, bound, in every agent brief (e);
`scripts/test-secrets-guard.sh` drives real canary fixtures (f). Glob stays free (paths only). Known limits, named in the
hook header: a script that opens a file itself, a name built at run time, a value already in the environment, a
repository's own git filters. Part (c) is **F13**; dev credentials the agent may use are **F14**. Review round 3's
follow-ups (a failing `cd`, quote-aware backticks, `timeout` / `nice` wrappers, a deny reason's placeholder) are in the
slice-106 archive.

**F13 shipped with slice-110 (2026-12-15)** — `hooks/secrets-mask.sh`, a PostToolUse hook for every tool, runs
`secrets-guard.sh --mask`: a value from one of the project's secret files that a tool printed anyway reaches the model as
`‹masked:KEY›` (`updatedToolOutput`, the shape kept). Secret by a whole part of the key's name or by looking random; PEM,
JWTs, URL userinfo and bare values always; `${VAR}`, numbers, hosts, paths and tracked example values never. Read per
call, never stored; a dev file passing the guard's checks is left out; in doubt the output is withheld. Known limits in
the guard header; the round-3 edges are **F13b**.

**F10 — visual check before every hand-over (user, 2026-11-11).** *Why:* a real autopilot run (a Laravel / Filament
project, five slices, every Phase 5 verified by command, hundreds of tests green, review clear) presented a UI the owner
rejected on first sight — a list wider than its container with the row action cut off, a table grown past 4000 px
because every slice added columns to it, a detail view unstyled because the theme CSS was never rebuilt, and two
"fixes" that made it worse (all counters concatenated into one text line, a raw English enum value in a German UI, a
column without a minimum width overflowing its neighbours). The owner: a visual quality check belongs to development;
banal defects are removed before anything is presented. Acceptance: would an experienced developer show this to a
client?
*Gaps it exposed:* Phase 5 by command (D35) runs tests only — no check sees the rendered page, and green read as done;
the UX demo script hands the visual check to the human at a5, i.e. after presenting; `slice-builder` has no duty to look
at what it built (`agent-browser` is a required tool, but named only for 5a demos); `code-reviewer` sees the diff, where
layout defects hardly show; a stack-pack does not name its asset build step (Filament theme: `npm run build` after view
or class changes); the master relays the a5 digest without opening a page; several slices changing one UI element are
each fine and broken together — nothing looks across slices.
*Check catalogue (minimum):* every affected page (list, detail, edit, modals, empty and error states), with real data
where possible; light and dark when the project has both; widths 768 / 1024 / 1280 / 1920 — no page or table wider
than its container unless it scrolls on purpose, measured (`scrollWidth` > `clientWidth` of the page and the container,
per width); alignment of cells and headers; data shown structured and readable at a glance (no concatenated value
strings, no raw / English / enum values in a localised UI, zeros left out, the important highlighted); state variants
(toggled columns shown, filters active, long content); build artefacts current before checking; persisted UI state
(e.g. column visibility in the session) taken into account and named to the human; against a design reference, the
stated deviation.
*Open decisions (a D-entry first):* **when** it runs — after Phase 4's last UI sub-task, before 5a / inside the
autopilot's Phase 5, in Phase 8, and by the master before a5 (also once per epic, across slices); **how CRAFT knows** a
slice touches the UI — diff paths the stack-pack declares (views, CSS, components) or a plan field naming the pages;
**with what** — `agent-browser`, or Claude in Chrome where present; login stays the human's, no credentials read or
typed; **the evidence** — a `## Visual Evidence` section written by a helper (pages, widths, modes, findings,
screenshot paths), the measurable part (overflow per width) by script, the rest judged by the builder, a fresh reviewer
with the screenshots, or an agent of its own; a visible layout defect is at least a Light, an unusable page a Heavy
review finding; **how a deviation from a design reference is measured** and where its tolerance is configured; **what
the autopilot does** when the check cannot run (no browser, no session) — a stop, or a marked line in the a5 digest,
never a silent skip. Candidate sites: the baseline and the workflow skill (the gate), `/craft:build` and `/craft:test`,
`verify-run.sh` (complemented, not replaced), `agents/slice-builder.md`, `agents/code-reviewer.md`, `/craft:execute`
a3 / a5, each stack-pack's UI path filter and build step, the slice-plan template. Plan it as an epic; nothing is built
before the owner approves the cut.

**F6 complete, released as CRAFT 2.0.0 (2026-10-13).** epic-003 landed on `main` with slice-060 (`ae0875c Merge
epic-003: Autopilot Mode`); every decomposition entry has a slice. The release (rules.md → Deployment: autopilot ships as
2.0.0) was held from 2026-10-06 until the user's go: `0ebff01 chore(release): bump version to 2.0.0`, pushed, tagged
`v2.0.0`, GitHub release from the CHANGELOG's `[2.0.0]` section (https://github.com/ChriRas/craft/releases/tag/v2.0.0).
Slice-060's human test (c) part B (real idle ≥ 1 h) is **dropped** (user,
2026-10-07: not a release blocker). The follow-ups R1-1 / R1-2 (archive → Follow-ups) shipped with slice-070
(`cache-guard-disarm-on-answer`, 2026-10-07). B25's human test on a scratch GitHub repo is **no longer a release
blocker** (user, 2026-10-13) — it is backlog item **B40**. **Release docs prepared with slice-081 (2026-10-09):** CHANGELOG `[Unreleased]` reads as the 2.0
release notes (opening + upgrade note), README 2.0 pass, bilingual CONTRIBUTING, docs site in full mode — the version
stays 1.8.0; the cut itself is bump `plugin.json` + `marketplace.json`, move `[Unreleased]` under a `[2.0.0]` heading (an empty
`[Unreleased]` stays), push, tag, release from that section (CONTRIBUTING → How a release happens).

**B38 shipped with slice-082 (2026-10-12)** — all five hooks run as `bash "${CLAUDE_PLUGIN_ROOT}/hooks/<name>.sh"`, so a
plugin path with a space starts them; `scripts/test-toolchain-check.sh` binds every `hooks.json` command hook to that form
and every `hooks/*.sh` to one registration. Not the exec form (`args`, Claude Code ≥ 2.1.139): review R1-1 found that an
older Claude Code most likely drops `args` and runs a bare `bash` on the hook payload — code from a prompt would run
outside the permission system. Fail-closed for the guard is **B39**.

**B33 shipped with slice-078 (2026-10-08)** — which linked worktrees are CRAFT's is decided by
`scripts/worktree-kinds.sh` (a branch carrying a `slice-<NNN>` / `epic-<NNN>` token); a detached worktree or a foreign
branch no longer counts. `/craft:commit` Mode Detection steps 0 and 1, A6 and Step 7's In-place-finalize read its `CRAFT_COUNT=` and name each
foreign worktree in one `·` line; `/craft:execute` P5–P7 read it too (scope widened in Phase 4 — they warned falsely). Known limit:
a `Branch name pattern` without `<slice-id>` reads foreign. `scripts/test-worktree-kinds.sh` covers it.
Its review follow-up R1-2 shipped with slice-079 (2026-10-08): A6 reads the mode Mode Detection found instead of a
worktree count, and step 2 names each CRAFT worktree that is no finalize target.
R1-4 of slice-079 shipped with slice-080 (2026-10-09): Step 7's In-place-finalize reads that mode and the start branch
Mode Detection holds, so an in-place slice lands on the trunk whatever other worktrees exist.

**B27 shipped with slice-069 (2026-10-07)** — the autopilot's run-start briefing is printed by
`scripts/autopilot-briefing.sh` (the whole block, its "Stops for you at" lines included); `/craft:execute` a1 and the plan
gate only relay it unchanged, a helper error stops a1 (`⛔ … briefing failed`) and is one `⚠` line at the gate. Slice states
come from `execute-resume-state.sh`; the order puts a resume slice first, then topological by `Depends-On`, ties in
decomposition order (s1 states the same tie-break). `scripts/test-autopilot-briefing.sh` covers it.

**B25 shipped with slice-068 (2026-10-07)** — D39: under `pull-request` + `Protected-main: yes`, `/craft:commit`'s
Epic-close mode closes a finished epic in two passes. The first commits the decisions, the epic archive and the epic
plan's removal (`plan-landing.sh close --keep-copy`) on the branch the PR carries — the epic branch a5's PR left, or, for
a sequential epic and for an autopilot epic whose PR merged first, a close branch `<epic-id>-<slug>-close` cut from the
synced trunk with a close PR of its own — and sets the epic plan to `Status: awaiting-approval`; the second, after the
GitHub approval, is Step 6's second invocation (`gh pr merge --merge`, never `--admin`), `plan-landing.sh sync`,
`git branch -d` and Step 7b. `epic-close-state.sh` reads the plan at `awaiting-approval` as `STATE=closing` and a merged
`PR #<N> opened` epic as `closable`. a5's PR hand-over says to run `/craft:commit` first, then approve. Shown by
`scripts/test-epic-close-state.sh` (helper fixtures and pinned prose) only; the real effect on GitHub is not.
**Known limit: the PR path is not tested on real GitHub** — deferred past 2.0 (user, 2026-10-13: a solo, trunk-based
maintainer does not use it, it already shipped in v1.8.0, and a failure stops before writing or leaves a half-done close
to tidy by hand, nothing lost). The test is backlog item **B40**. Further known limits: a squash or rebase merge of the epic's PR leaves no merge
commit for the helper to find, so the epic stays `pr-path`; a push after an approval can dismiss it, hence the order.

**B15 shipped with slice-067 (2026-10-07)**, including the worktree commit gap it uncovered — in parallel worktree mode
nothing ever committed in a slice worktree. `/craft:execute` step 5 hands the main checkout's plan into every new worktree
(`scripts/plan-roundtrip.sh in`, a record that hides itself through `.craft/.gitignore`), so a slice's plan needs no commit
and `plan_not_committed` is an epic-line reason only; step 6 commits the slice's work on its branch
(`tree-dirt-state.sh --scope slice-worktree`), reads the plan back (`back`) and only then merges or stashes; `/craft:commit`
A3 checks the slice worktrees, and Step 7 releases the handed-in copy (`release`, which also hides CRAFT's own files at the worktree: the `.primed` seed, `.hook-env`, a resolved handoff marker) before `git worktree remove`. Open
follow-ups, not built: (2) Epic-finalize — `/craft:commit` A1 accepts exactly one plan at `committing`, so a parallel epic
with N read-back slices still aborts there, and Mode Detection can match the epic worktree and a slice worktree at once;
(3) `/craft:abort` and `/craft:worktree-clean` still refuse a worktree that holds the handed-in plan, as they do for any
uncommitted work; (4) the epic line keeps `plan_not_committed` — a never-committed epic plan still stops a parallel epic;
(5) execute step 5 seeds `.primed` at the worktree root, not below a subdirectory project's prefix.

**B17 shipped with slice-065 (2026-10-07)** — the settings helpers (`ensure-readonly-context.sh`,
`ensure-worktree-trust.sh`) ask `ensure-gitignore.sh --verdict` from the repository root, so `GITIGNORED=` judges the
`settings.local.json` they write, also in a subdirectory project, and `/craft:execute`'s `GITIGNORED=no` line names that
file. Follow-up candidates, not built: (1) `ensure-gitignore.sh`'s CRAFT local-state path
`.claude/settings.local.json` is anchored to the project dir, so `/craft:prime` 4f and `/craft:onboard` cover a file
Claude Code ≥ 2.1.211 no longer uses in a subdirectory project, and never the repo-root one — a design decision about
the block's anchoring; (2) `ensure-readonly-context.sh` reads `rules.md` at the repository root while the guard
(`hooks/readonly-context-guard.sh`) reads it at the project dir, so the two can disagree on the declared connected
projects in a subdirectory project; (3) exceptions to the repo-root settings file — a linked git worktree (Claude Code
uses the main checkout's root file, the helpers take the worktree root) and the docs' other cases (repository root =
home directory, foreign ownership, Windows).

**B5 shipped with slice-064 (2026-10-07)** — `/craft:prime` shows a hook bash older than the Bash tool's as an
informational `· Hook bash:` line (the helper's `HOOK_REMEDY` says CRAFT's hooks are bash-3.2-compatible and unaffected;
`STATUS=hook-mismatch` / exit 10 are unchanged), and the status-graph harness's guard aborts only on `BASH=too-old`, with
a focused message — a missing python3 no longer stops it. `scripts/test-toolchain-check.sh` covers both.

**B23 shipped with slice-063 (2026-10-07)** — every `## Autopilot Log` line is written by `scripts/autopilot-log.sh`
(the helper's clock, placement and landed check; a slice step refused before this invocation's `run started`, keyed to
the execute lock's `SINCE=`); step 1c and a4 read the slice list through `execute-resume-state.sh --slices-from`, and a
conflict on a4's re-run stops before a5; `.craft/tmp/` is the master's one place for its own files. The a1 block's
content is still prose → **B27**.

**B26 shipped with slice-062 (2026-10-06)** — D38: every epic archive is written from `templates/epic-archive.md.template`
(commits only in the frontmatter, slice follow-ups by reference), and the mode, renamed Epic-close, closes a sequential or
hand-worked epic too — `/craft:execute` s5 hands over to `/craft:commit` like a5.

**B24 shipped with slice-061 (2026-10-06)** — D37: after a5 `[Y]` (`direct`), `/craft:commit`'s Epic-close mode (named Autopilot-epic-close until slice-062)
walks the epic decisions, writes and commits the epic archive, closes the epic plan and deletes the merged epic branch;
`scripts/epic-close-state.sh` decides whether an epic is ready. The PR path shipped as B25 (see its note above).

**F9 shipped with slice-059 (2026-10-06).** `/craft:prime` step 4h and `/craft:onboard` offer to wire the statusline tap
the budget guard reads (`scripts/ensure-statusline-tap.sh`, D36: only on a yes, with a backup, reversible). Its follow-up
R1-10 — a fail-open wired form, so the user's statusline survives an uninstalled CRAFT — is in
`.claude/project/slices/slice-059-statusline-tap-wiring.md` → Follow-ups. Still to show: the real-file test after the release.

**R1 shipped with slice-043 — CRAFT v1.5.0 (2026-09-15).** The installed runtime carries slice-032 … slice-042; a fresh
session's `/craft:prime` reports v1.5.0 without drift, and the D33 Dock launch showed the hook receiving the Homebrew bash
(details in `.claude/project/slices/slice-043-r1-release.md`). Still unshown by a real run: push / PR / backfill and the
worktree finalize modes under protected main (slice-040), `/craft:execute` A6 against a real epic (slice-041), the
interactive `/craft:continue` 4a dialog (slice-042). `test-docs-site.sh` does not check the required-tools list.

**B11 shipped with slice-042.** Its follow-up R1-15 (a resume records no answer to the handoff's question, so a
subagent re-run meets it again) is in `.claude/project/slices/slice-042-b11-handoff-resolution-from-paused.md` →
Follow-ups; it is roadmap **B18** now — slice-049 (the autopilot loop) deferred it until a real run shows a repeating question.

**B12 shipped with slice-041.** Its follow-up R1-9 (the other `## Slice Decomposition` readers — `/craft:commit`
Epic-finalize, `/craft:execute` s0, `/craft:continue` — still judge entries themselves) is in
`.claude/project/slices/slice-041-b12-epic-slice-id-link.md` → Follow-ups; worth folding into F6's orchestrator work.

**B19 shipped with slice-050 (2026-09-30)** — D34: CRAFT never goes around a user rule that denies or asks on removing
files. Closed plans move into the read-blocked `.claude/plans/.closed/` when such a rule applies (automatically, no
confirmation), a helper never deletes, the execute lock carries its state (a lock this very session holds goes to the
human), and `/craft:prime` hints a copy-ready cleanup command. Details and known limits in
`.claude/project/slices/slice-050-b19-delete-safe-cleanup.md`. Its follow-up — parallel mode's checkpoint removal — is
**shipped with slice-066** (the record stays as append-only state, hidden by a nested `.craft/.gitignore`). Still the user's own settings work: three tiers — recursive removal denied, single-file removal on `ask`, CRAFT's
move as the third; a rule for `rm -r` followed by a space does not match `-rf` or `-fr`, so tier 1 needs several patterns
and a test.

**B21 — slice-056 (2026-10-01).** The autopilot no longer stops at Phase 7: candidates become fixed-prefix decision lines,
carried into the archive and read into the a5 digest by command. The missing `⛔` line did **not** reproduce (probe run 2
logged its stop) — most likely the user's Esc. The other a5 / a1 drift probes 3 and 4 showed is **B22** — the digest itself included: it lists the candidates correct in
content but from memory, and a prose `grep -hF` instruction did not bind it.

**B22 — slice-057 (2026-10-02).** The epic-end digest is generated: `scripts/epic-digest.sh` prints the whole
*Autopilot — epic complete* block and a5 relays it unchanged, so the candidates, the UX demo script and its dates come
from the files. The lock is released only after `[Y]` / `[N]`; `▶ · <epic-id> · sign-off asked` precedes the question, and
an unanswered question writes no `■` line — a re-run asks again. B22's a1 and `/tmp` items moved to **B23**.

**F6 — Autopilot mode.** Banked as D32 (2026-09-12); design record with verified facts, touchpoint
matrix and open spike items in `.claude/project/design/autopilot-mode.md`. F4 shipped (slice-033):
the bash ≥ 5.0 baseline its usage/cache sensor scripts assume is in place. B2 shipped (slice-032):
slices that change `commands/` / `agents/` are verified via headless `--plugin-dir` probes (D33),
not the running session. Starts with a spike slice (statusline refresh during subagent runs, blocked-prompt API behavior, subagent cache
TTL, `fable` alias vs. `model-defaults.md`). Couples to D2: planner/architect/reviewer vs. builder
are exactly the capability tiers D2 wants to name. **Prerequisites** (assessed 2026-09-14, updated 2026-09-15, design record §11): all done —
B12 (slice-041), B11 (slice-042), the R1 release (slice-043, v1.5.0); next is the F6 spike slice. **The autopilot builder works in place** on the epic branch (user,
2026-09-15, design record §9 Q7) — so B15 is no F6 prerequisite — and the run must show the human how it proceeds
(in place, branch, occupied checkout, slice order, stops, pause / resume).

**F7 — Idle cache guard (braindump, 2026-09-13).** *Problem:* a human who leaves mid-session (lunch,
a question the agent asked and nobody answers) returns after the prompt-cache TTL has expired; the next
prompt re-processes the whole conversation as uncached input, however full the window is — pure cost,
no progress. *Idea:* watch the idle time; shortly before expiry (~55 min on a 1 h TTL) the agent
notices the human is gone and secures the state, so a fresh session resumes exactly where they left.
*User decisions:* scope = **active slices only** (reuse `/craft:handoff` → slice plan; sessions
without a slice stay unguarded); on wake = **write handoff + keep the cache warm (bounded repeats) +
block a prompt into a cold session** with the restart instruction (`/clear` → `/craft:continue`);
placed **after F6**, and F6 §7 stays autopilot-specific. *Verified 2026-09-13 (code.claude.com
hooks + prompt-caching docs):* the main session gets 1 h TTL on a subscription within its included usage, 5 m
in overage and for subagents; async command hooks have no enforced timeout; an `asyncRewake` hook
exiting 2 wakes Claude immediately even when idle; `Notification` `idle_prompt` fires ~60 s after a
turn ends; hooks fire with no dedup across firings. *Mechanism sketch:* a turn-end hook spawns an
`asyncRewake` sleeper tagged with a generation token; `UserPromptSubmit` bumps the token so a returning
human silently cancels it; the woken turn reads the still-warm cache (cheap) and writes the handoff;
each further wake refreshes the TTL (cap N, then stop and let it go cold); the prompt block uses
`prompt_cache.expires_at` / `recache_tokens_if_cold` (statusline JSON — undocumented, may change).
*Spike items:* does an open `AskUserQuestion` / permission dialog end the turn (Stop) or not?
Does a rewake work while a dialog is open? Which hook event carries the sleeper best (Stop vs.
`idle_prompt`)? Cost of N keep-warm reads vs. one cold re-write (verify current pricing), and
what to do on a 5 m TTL (overage) — likely skip keep-warm and handoff early. Is the pre-emptive F6 §7
handoff enough to reuse, or should F6 §7 later adopt F7's sleeper? Opt-in via the CRAFT profile, or on by default?

**F5 — Windows support.** Official docs (2026-09-12): native Windows runs without Git for Windows;
Git Bash only *enables* the Bash tool, and shell-form hook commands run through Git Bash — or PowerShell when
Git Bash is absent. A PowerShell-only setup therefore breaks CRAFT: all five hooks call `bash "${CLAUDE_PLUGIN_ROOT}/…"`
(quoted shell form since slice-082), so the read-only guard would then fail open — a non-starting hook blocks nothing;
verify. Commands prescribe bash syntax, `scripts/` is bash. No PowerShell port (it would describe every rule twice).
Instead: require Git for Windows or WSL 2, detect the PowerShell-only case in `/craft:prime`, document
it. Open risks even with Git Bash: `python3` often absent or a Store alias; hook `tool_input` paths
arrive with backslashes, and the read-only guard's normalizer is POSIX-shaped. Needs a real Windows
machine to test — until then, WSL 2 is the only setup that can be recommended with confidence.

**F3 — Cleanup skill.** Epic. Novel core = fidelity check: strip/condense comments → fresh-context review must reconstruct the same information breadth (fixed "why does this exist / what decision does this encode" battery, diffed before/after) → write back on loss. Scope param repo/epic/slice; uses archive context; interactive; may drop now-irrelevant historical decisions.

**D2 — Model tiers.** Bind roles to capability tiers, not model names; project maps tiers → models (Fable 5 becomes config, not code). Serves token-efficiency (expensive reasoning only at hard phases). Couples to D1's spawn-threshold (make it tier-configurable). Caveats: verify Fable 5's real behavior before rewriting policy; "open to other coding tools" is the separate, larger track F8.

**F8 — Other AI coding agents (braindump, 2026-09-14).** *Goal (user):* CRAFT's workflow and harness usable from AI
coding agents other than Claude Code — named: OpenAI Codex CLI, OpenCode — placed at the very end of the chain, after
F6 and everything before it. *Nothing about those tools is verified yet* — their extension points (instruction files,
custom commands, sub-agents, hooks, MCP, plugin packaging, headless mode) change fast; research each one before any
design. *What is Claude-Code-bound today (from the repo):* the plugin manifest + marketplace, `commands/` as slash
commands, `skills/`, `agents/` spawned via the Task tool, the three `hooks/` (SessionStart prime trigger, the read-only
guard, the hook-env record), `${CLAUDE_PLUGIN_ROOT}` path resolution, `AskUserQuestion`-style dialogs, `CLAUDE.md`,
headless `claude -p --plugin-dir` probes (D33), and for F6 the statusline JSON. *Already portable:* the Markdown
methodology, `scripts/` helpers and harnesses, git / gh. *Open questions:* one neutral core with generated per-tool
adapters vs. hand-written ports — the tabu "a rule is never described twice" rules out parallel copies; which
guarantees survive where a tool has no hooks (the read-only guard fails open) or no sub-agents (fresh-context review,
D28); how model tiers (D2) map onto non-Anthropic models; whether context-mode / agent-browser stay required.

**B45 — Flaky `--check-line` check in `test-usage-state.sh` (slice-102 Phase 8, 2026-12-11).** *Observed:* in a full
run of all 31 harnesses (2026-12-11, about 13:30–14:05 CET) one check failed — "--check-line accepts the estimated field —
got 'no', want 'yes'" — and the harness passed 253/253 when run again at 14:08. The fixture's times come from the clock:
`R5` is a whole hour ahead of `now`, `H5` its `HH:MM`, and the log line under test ends `five_hour ~70 % until $H5`. The
cause is not known yet; the harness prints no `REASON=` for this check. *Fix direction:* print the helper's `REASON=` on
a failed `expect`, reproduce with a pinned clock (or an hour boundary), then make the fixture's times independent of the
wall clock. A red harness that turns green on a rerun weakens every "keep green" gate.

**F12 — One click question per open point at the autopilot's human stops (user, 2026-12-12).** *Observed:* when an
autopilot run has planned an epic's slices, several points still need the human — the slice-planners' `NEEDS-HUMAN:`
lines, open plan-review findings (`P<n>-<k>`), failed checks. Today they reach the human as one dense block of prose
(the plan gate, `references/execute.md` → `output-autopilot`, which carries `<!-- craft:choice none -->`), followed by a
single pre-selected answer with recommendations (`[Y]` / `[R]` / `[N]`). The human has to hunt for each question and its
context in the running text. *Wish:* every question complex becomes its own multiple-choice `AskUserQuestion` — the
question and the context needed to judge it in the question text (slice-098's `craft:choice content` rule), the
recommended answer first, `Other` for a free answer — so the human answers point by point instead of searching. The
answers then feed the revision (`[R]` notes to the planner) or the approval. *To clarify when planned:* scope — only the
plan gate, or every autopilot human stop (a2 stops, handoffs, the epic-end sign-off); how answers per question map onto
`[Y]` / `[R]` / `[N]` and the `plan gate approved:` line `scripts/plan-gate-state.sh` reads; more than four points or
options (split into several calls, nothing dropped); how `scripts/test-choice-prompts.sh` binds the new sites. Related:
B44 (no agent resolves a human gate in the human's place), slice-098 (content into the question text). Not part of
epic-008.
