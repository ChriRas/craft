---
description: Autonomously execute an epic or single slice. Parallel worktree mode (default) creates parallel git worktrees and delegates Phase 4–7 to subagents per slice, merging into an epic-branch; in-place mode builds a single slice on a branch in the main checkout, halts before Phase 5 for IDE review (resumed via /craft:release); sequential epic mode runs an epic's slices one-by-one in place, landing each per slice — committed directly on the trunk (direct) or via an approved PR (pull-request/protected-main) — with a review halt between; `--autopilot` runs an epic's slices one-by-one in place on its epic branch with foreground slice-builders and no halt between them — planning unplanned entries with slice-planner agents behind one plan gate first — stopping only where a human is needed and asking at the end whether to merge into main.
argument-hint: "<epic-NNN [--autopilot] | slice-NNN>"
allowed-tools: ["Bash", "Read", "Write", "Edit", "Glob", "Grep", "Task"]
---

# /craft:execute — Autonomous Build Orchestrator

## Purpose

Turn a planned epic (or a single planned slice) into shipped code without per-phase user intervention. Spawns one git worktree per runnable slice, runs Phases 4–7 inside each via the `slice-builder` subagent, merges slice-branches into a dedicated epic-branch as they complete, and stops for human review only at epic-end (or after each slice if the epic's `## Review Checkpoints` opts in).

This command is a **durable-state mutation** (creates worktrees, branches, merge commits; updates slice/epic plans) and follows the Pre/Post-Assertion pattern documented in `skills/workflow/SKILL.md`.

For a single slice without an epic, the orchestrator runs the same loop with one worktree; the final merge target is `main` rather than an epic-branch.

---

## Pre-flight

> **Ensure-primed gate** — before the checks below, if the session marker `.claude/plans/.primed` is absent, emit *"Session not primed — running /craft:prime first"*, run `/craft:prime` (it loads project context, verifies the required tools, and writes the marker), then resume this command. Silent no-op when the marker is already present. Defined in `skills/workflow/SKILL.md` → **Session Priming Gate**.

### Step 1 — Hold project knowledge

- `Read` `.claude/project/intent.md` and `.claude/project/rules.md`. Hold both in context.
- `Read` the project's `## Worktree Settings` section in `rules.md`, if present. Note any overrides for `Worktree path pattern` or `Branch name pattern`; otherwise use defaults (`../<repo>-worktrees/<slice-id>-<slug>/` and `<slice-id>-<slug>`).
- `Read` `.claude/project/craft-profile.md`, if present. Note `Execution → Mode` (`worktree` | `in-place`), `Commit Policy → Auto-commit` (`on` | `off`), and `Epic Mode → Default` (`parallel` | `sequential`). When the profile or a field is absent, apply the documented defaults — `Mode: worktree`, `Auto-commit: on`, `Epic Mode: parallel` (see `craft-profile-defaults.md`). In Procedure step 1b, `Execution → Mode` selects the path for a **single-slice** target and `Epic Mode` for an **epic** target.

### Step 2 — Resolve target

The argument is `epic-NNN` or `slice-NNN`. If absent, abort: *"`/craft:execute` requires a target (`epic-NNN` or `slice-NNN`). Run `/craft:epic` or `/craft:plan` first, then call `/craft:execute <target>`."*

A second argument `--autopilot` selects the **Autopilot run** (below) and is valid on an epic target only. On a
slice target, abort: *"`--autopilot` runs an epic. Run the slice with `/craft:execute <slice-NNN>`, or list it in an
epic."* It is chosen per run, never read from the profile: an autopilot run is one the human starts on purpose (D32).

---

## Pre-Assertions

Run A1–A7 (`pre-a1` … `pre-a7`). Any failure stops the command before any worktree is created.

---

## Procedure (Autonomy Level 2 inside plan scope, Level 0 for the final commit)

Step 1 (`step-1`, the lock) runs first, on every path; then:

### 1b. Branch on mode

Pick the path from the target kind and the profile:

- **Single-slice target** — branch on `Execution → Mode` (default `worktree`):
  - **`worktree`** (default) — continue with steps 1c–10 (`step-1c` … `step-10`): the parallel, worktree-isolated path. Its work is committed per sub-task inside the worktree — by step 6, once the slice clears review; the build itself never commits — because its merge model depends on commits on the slice branch (epic Decision C), so `Auto-commit: off` is ignored here.
  - **`in-place`** — skip steps 1c–10 entirely and follow the **In-place path** sub-procedure (`in-place`, `i1` … `i3`). It builds the single slice on a branch in the main checkout, makes no commits, and halts before Phase 5 for human IDE review.
- **Epic target with `--autopilot`** — follow the **Autopilot run** below, whatever `Epic Mode` says: its a0 has
  already settled the epic branch (before A6), so step 1c runs with that branch as the trunk; then skip steps 2–10 and
  follow the Sequential epic path with the autopilot deltas.
- **Epic target** — branch on `Epic Mode` (default `parallel`):
  - **`parallel`** (default) — continue with steps 1c–10 (`step-1c` … `step-10`): the worktree fan-out + epic-branch merge.
  - **`sequential`** — run step 1c, then skip steps 2–10 and follow the **Sequential epic path** sub-procedure (`sequential`, `s0` … `s5`). It runs the epic's slices **one-by-one in dependency order**, each built in the main checkout and landed per slice (committed on the trunk under `direct`, or via an approved PR under `pull-request` + `Protected-main: yes`), halting for review between slices. (`Execution → Mode` governs single-slice targets only; it does not apply to epic targets — an epic runs in place via `Epic Mode: sequential`, per A7.)

---

## Autopilot run (`--autopilot`)

An epic run the human starts on purpose and then leaves (D32): the epic's slices are built one-by-one **in place on
the epic branch** by a foreground `slice-builder`, landed there by `/craft:commit` at Level 2, and the run moves on to
the next slice without a halt. It **is** the Sequential epic path — order, resume, held slices and landing are s1–s3's,
and are not restated here. This section lists only where an autopilot run differs. `main` does not move until the
human says yes at the end (a5).

<!-- craft:choice none -->

**Every human stop stays, but one.** A review escalation, a debug protocol, a scope question, a blocker and a builder
failure all stop the run (a2), and so does Phase 5's `[W]/[B]/[U]` — unless the slice's committed checks pass by command
(`/craft:test` → Subagent Mode step 0a, D35); the product feel then goes to the human at a5 through `## UX Demo Script`.
What the run takes over is only what needs no judgment: the order, the resume, the spawn, the commit split and the `[K]`
default. Planning an entry nobody planned is no longer a rejection either: `slice-planner` agents plan it and the
human approves the package once, at the plan gate (**ap**) — the run's one stop before it builds. Removing further
stops is the work of later epic-003 slices.

### a0 — Preconditions and the epic branch (after A4, before A6 and before the lock)

a0 runs inside the Pre-Assertions (A6 says where), so a stop here has created nothing and holds no lock yet — the
relaunch its message asks for does not trip A4.

1. **Foreground builders.** `Bash` `printenv CLAUDE_CODE_DISABLE_BACKGROUND_TASKS` must print `1`. Otherwise stop before
   anything is created: *"Autopilot needs foreground builders. Quit this session and start it with
   `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS=1 claude`, then run `/craft:execute <epic-NNN> --autopilot` again."* — the
   master delivers each builder's result once only in the foreground (design record §9 Q8).
2. **Model note.** If this session does not run on Sonnet, say so in one line and continue: the master mostly reads
   helper output and digests, and on Opus it costs 2.5× for that (design record §4). Never switch the model yourself.
3. **The epic branch** — `epic-<NNN>-<slug>` from the epic plan's `Epic-ID:` / `Epic-Slug:` (`Branch name pattern`
   does not apply; it names slice branches). By the current branch:
   - **the epic branch** → a re-run; keep it.
   - **the trunk**, `tree-dirt-state.sh` reports `DIRTY=no`, the epic branch does not exist → `git checkout -b <epic-branch>`.
   - **the trunk**, `DIRTY=no`, the epic branch exists → `git checkout <epic-branch>` (an earlier run stopped, and the
     human went back to the trunk).
   - anything else (another branch, or a dirty trunk) → stop and name it: the run builds on the epic branch only, and
     never carries changes it cannot account for onto it. A dirty trunk while the epic has a slice plan at an execution
     status is most likely that slice's work, carried along when the human left the epic branch: name
     `git checkout <epic-branch>` as the fix, which carries it back — never "commit or stash", which would put slice
     work on the trunk. Name commit or stash only when no slice of the epic is in flight.
4. **Then** A6–A7 run, the lock is taken (Procedure step 1; the cache guard is disarmed right after it — *The cache guard*), **ap** plans what A6 left unplanned, and step 1c runs with
   the epic branch as the trunk (step 1c, *autopilot run*). A `wrong_branch` or `dirty_without_open_slice` there aborts
   as step 1c says.

### The Autopilot Log — every line through the helper

Every step from ap on logs to the epic plan's `## Autopilot Log` — one line per event, never rewritten. It is the run's
durable record: a new session re-reads it instead of any chat history, and `plan-gate-state.sh`, `usage-state.sh` and
`epic-close-state.sh` read it. **The master never writes a log line itself** — the helper does, run from the project root:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/autopilot-log.sh" append "<epic-plan>" <glyph> <id> '<text>'
```

It reads the clock, places the line as the section's last line (inserting a missing section, dropping its
`(no autopilot run yet)` line) and checks that it landed; the line's format and its placement are defined once, in its
header. Wherever this command says *log `<glyph> · <id> · <text>`*, it means this call with those three arguments —
`<text>` single-quoted, each `'` in it written `'\''`, and one line — fold a line break (a human's note, an error's
later lines) into a space; the helper refuses a text with one. slice-049's master logged round, invented times; slice-057's probe
1 stamped a line five seconds after the file was last written — the clock is the helper's, not the master's.

- **Exit 0** → print the `LINE=` value — **write the log line first, then print it**: every `▶ / ✓ / ⛔ / ■` the master
  prints has its line, on every invocation, a resume included (a probe's re-run printed its `✓` and logged nothing,
  slice-049).
- **`ERROR=gate:no_run_started`** → a1 was skipped in this invocation: run a1 now, then the refused call again (a1).
- **No `LINE=` line** — any other non-zero exit, a call the permission check denied (slice-057's BUG-1: no exit code
  at all), no output. Where a step names its own handling (a5), that holds; everywhere else the run stops: print
  `⛔ · <epic-id> · not logged: <ERROR=, or a one-line cause>` — printed only, the log is what failed — release the
  lock, and tell the human what the line needs, by its kind:
  - an epic-ID line, or any `⛔` / `■` line (the gate never holds them) → print the refused call as its own code
    block, the plugin root resolved, to run once the cause is fixed;
  - a2's `▶` line → nothing: the re-run writes a fresh one;
  - a3's `✓` line → it is lost: the slice has landed, a re-run reads it `skip` and never writes it again — say so; only
    the budget forecast misses this slice's sample.
  After `ERROR=not_landed` the plan was written but the line did not check out: name the log section for the human to
  look at before anything is run again — a second call could write the line twice.

### The master's own files

The master writes no file outside the project. A file it needs for itself — a brief for a spawn, a command's output kept
for a later step — goes to `.craft/tmp/` in the project root: CRAFT local state, gitignored with `.craft/` and never
tree dirt (`scripts/tree-dirt-state.sh`). Never `/tmp`, `$TMPDIR` or another path outside the project (slice-056's
probe 3 left helper files there). Files in `.craft/tmp/` are left in place — the master issues no removal command, which
a user's rule on removing files would refuse (D34); helpers keep and remove their own temp files.

### ap — Plan the unplanned entries, then the plan gate (after the lock, before step 1c)

The one human stop an autopilot run keeps before it builds (design record §9 Q1): agents plan, the human approves the
package once. Whether the gate is still owed is derived, never stored —

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/plan-gate-state.sh" "<epic-plan>"
```

— run from the project root; its output lines and what each state means are defined in its header. **Skip ap** when A6
found no `unlinked` or `missing` entry **and** the helper prints `RESULT=clear`: a hand-planned epic, or one whose plans
the human already approved, runs as before. A helper that cannot run stops the run `⛔` (release the lock): without
it, nothing can say the gate was passed.

0. **Plans no entry links — ask first.** <!-- craft:choice typed --> Only when A6 found an `unlinked` or `missing` entry and the helper reports
   `ORPHAN_COUNT` above 0: an active plan no epic entry links may already plan one of those entries (a hand re-plan, a
   failed link, a planner cut off by Esc), and planning the entry again would build it twice. Whether it does is a
   content call, so ask — Level 0, before any planner runs — listing each `ORPHAN` line with the plan's title:
   `[P]` plan the unplanned entries anyway (the orphans are unrelated) · `[N]` stop, release the lock, and link or
   abort them first (`bash "<plugin-root>/scripts/epic-entry-link.sh" link "<epic-plan>" "<entry>" <slice-id>`, or
   `/craft:abort <slice-id>`). Log `▶ · <epic-id> · orphan plans: plan anyway — <slice-ids>` for `[P]`, or
   `■ · <epic-id> · orphan plans: stopped — <slice-ids>` for `[N]`. Arm the cache guard before asking
   <!-- craft:cache-guard arm --> and disarm it when the answer arrives <!-- craft:cache-guard disarm --> (*The cache guard*).
   **No `unlinked` or `missing` entry** (a re-run that owes only the gate) → skip 0–3 and go to 4.
1. **Allocate.** For every `unlinked` or `missing` entry, in decomposition order: take the next slice-ID from
   `.claude/plans/.next-id` (its A4 rule in `/craft:plan`: a missing file means `001`, a non-integer stops the run) and
   the plan path `.claude/plans/slice-<NNN>-<short-name>.md` (a taken path gets `/craft:plan`'s `-2`, `-3` suffix). Write
   `.next-id` **once**, past the last ID. Log `▶ · <epic-id> · planning <k> entries: <slice-id> (<entry>), …`.
2. **Spawn the planners.** Settle the model: follow `model-defaults.md` → **Spawn-Reachable Values** → *What a spawn site
   must do*, for the agent `slice-planner` — defined once, there. **If that file cannot be resolved** — neither
   `${CLAUDE_PLUGIN_ROOT}/model-defaults.md` nor `<project-root>/model-defaults.md` exists — spawn `slice-planner` with
   **no** `model` parameter, and emit `⚠ Could not read model-defaults.md — spawning slice-planner without a model; a
   project override, if any, was dropped.` (stated here because the pointer cannot deliver it, B-R7-1). Then spawn one
   `slice-planner` per entry via `Task`, all in one message, each with: the epic plan path, its entry (short-name and
   intent), its slice-ID and plan path, the other entries' IDs, and the plugin root `${CLAUDE_PLUGIN_ROOT}` resolved to
   its absolute path. Each spawn must return in the foreground, as a2's does. Correctness does not depend on the spawns
   running side by side: every file they write was allocated to them in 1.
3. **Link.** For each `PLANNED slice-<NNN> <path>` line, link its entry —
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/epic-entry-link.sh" link "<epic-plan>" "<entry>" slice-<NNN>` — and log
   `▶ · <slice-id> · planned from entry <entry>`. A `FAILED` line, a missing line, or a link `ERROR=` leaves that entry
   **failed**: log it `⛔`, keep its ID reserved (IDs are never handed out twice), and carry it to the gate.
4. **Check the package.** Per awaiting plan: `/craft:plan`'s P1–P3 on the file, and a `<!-- craft:verify -->` block in
   `## Test Strategy`. Over all the epic's plans: A6's dependency rule — every `Depends-On:` ID resolves, and the graph
   has no cycle; a violation is a failed check on the plans it names. Then run `plan-gate-state.sh` again; its `PLAN … GATE=awaiting` lines are the package, its
   `NEEDS_HUMAN=` counts are the open questions.
4b. **The plan review** — one `plan-architect` spawn per round (slice-055). The round's kind: `first` right after
   steps 1–3 ran in this invocation, `auto` right after an autonomous revision (below), `review-only` otherwise (after
   `[R]`, or when steps 0–3 were skipped). Settle the model: follow `model-defaults.md` → **Spawn-Reachable Values** →
   *What a spawn site must do*, for the agent `plan-architect` — defined once, there. **If that file cannot be
   resolved** — neither `${CLAUDE_PLUGIN_ROOT}/model-defaults.md` nor `<project-root>/model-defaults.md` exists — spawn
   `plan-architect` with **no** `model` parameter, and emit `⚠ Could not read model-defaults.md — spawning
   plan-architect without a model; a project override, if any, was dropped.` (the pointer cannot deliver it, B-R7-1).
   Spawn it in the foreground with: the epic plan path; every plan of the epic the helper lists, each marked
   **revisable** (`GATE=awaiting`) or **not** (`GATE=hand` — hand-planned — or `GATE=approved` — passed an earlier gate,
   perhaps already building): only a `GATE=awaiting` plan is revised autonomously; the round number (`ARCH_NEXT_ROUND`)
   and kind; the earlier findings (their `P<n>-<k>` lines in `## Plan Review`, each with its resolution); the plugin
   root resolved to its absolute path. Record its
   answer in the epic plan's `## Plan Review`, in the format `plan-gate-state.sh`'s header defines (a missing section
   goes directly above `## UX Demo Script`, else above `## Autopilot Log`; drop its `(no plan review yet)` line): this
   round's heading, one finding line per `FINDING` numbered `P<n>-1`, `P<n>-2`, … with the resolution `open`, and a
   `- note · <ID> still open: <text>` line per `VERDICT … open`. A `VERDICT <ID> holds` sets that earlier line's
   resolution to `resolved in round <n>` in place — besides the gate's `accepted at gate` (5, `[Y]`), the only change
   ever made to an earlier line. Log
   `▶ · <epic-id> · plan review round <n> (<kind>): <f> finding(s), <r> to revise`. A spawn that returns no `RESULT`
   line is retried once; failing again, log `⛔ · <epic-id> · plan review failed` and go to 5, where the gate says the
   review did not run.
   **Autonomous revision** — only when this round is `first` or `auto`, the helper (run again) reports
   `ARCH_AUTO_LEFT` above 0, and a `revise` finding **raised in this round** names a `GATE=awaiting` plan: log
   `▶ · <epic-id> · plan review → revise: <slice-ids>`, spawn **one** `slice-planner` per awaiting plan a `revise`
   finding names — its slice list names exactly the plans that must change — with the notes and IDs of **every** such
   finding that names that plan, never two planners on one plan (step 2's model rule;
   `/craft:plan` → Subagent Mode, *An `[R]` round*, the note coming from the architect), then back to 4 and 4b as an
   `auto` round. Otherwise go to 5. To the gate go: a `revise` finding on a plan that is not revisable; an earlier
   `revise` finding this round's `VERDICT` keeps open — its planner already applied the note or recorded why not, and
   asking again is the human's call; a `review-only` round's findings; and those left when the two autonomous rounds
   are spent.
5. **The gate** — Level 0, a stop that waits on the human. <!-- craft:choice typed --> Log `▶ · <epic-id> · plan gate shown: <slice-id>, …`, run the briefing
   helper (its part of the block, below), arm the cache guard <!-- craft:cache-guard arm --> (the last tool call before
   the block is printed; the human's answer disarms it <!-- craft:cache-guard disarm -->, *The cache guard*), then emit
   *Autopilot — plan gate*
   (Output Format): per awaiting plan its title, the `## Goal` sentence, Trigger / Effect / Test in one line each, the
   sub-task count, `Depends-On`, the verify-check count, every `NEEDS-HUMAN:` line as written and every failed check;
   every failed entry with its reserved ID; the plan review — its rounds, and every open finding (`ARCH FINDING=… OPEN=yes`
   and `ARCH_MALFORMED` lines) as written in `## Plan Review`, or that the review did not run; an `ARCH_MALFORMED` line
   with *"⚠ unreadable plan-review line <n> — correct it by hand in `## Plan Review`; autonomous revision stays off
   until then"*; then how the run will go: the output of the briefing helper (a1) —
   `bash "${CLAUDE_PLUGIN_ROOT}/scripts/autopilot-briefing.sh" --trunk <trunk> "<epic-plan>"`, run once, before the
   arm — relayed **unchanged**, as a1 does. When the helper fails, print one line `⚠ run briefing not generated: <ERROR=>` in its
   place: no stop, the plan gate goes on. Offer `[Y]` only
   when no plan failed a check, no entry failed, and `NEEDS_HUMAN_COUNT=0` — open plan-review findings do not withhold it:
   whether the package is right is the human's call:
   - **`[Y]`** → log `✓ · <epic-id> · plan gate approved: <every awaiting slice-id, comma-separated>` — the line
     `plan-gate-state.sh` reads, so it names every plan the human saw. With open plan-review findings, log next
     `▶ · <epic-id> · approved with open plan-review findings: <IDs>` — a line of its own, so the approval line keeps
     the one shape `plan-gate-state.sh` reads — and set each of those findings' resolution to `accepted at gate` in
     place, so a later planning pass of the epic neither shows nor re-checks them (an `ARCH_MALFORMED` line has no ID
     and stays as it is). Then run A6 again (every entry must resolve now, the dependency graph over all plans) and go
     on with step 1c.
   - **`[R] <slice-id>[, …] — <note>`** — a failed entry is named by the reserved ID the gate shows on its line; a plan
     that is not `GATE=awaiting` (hand-planned, or approved at an earlier gate and perhaps building) is refused with
     *"<slice-id> is not awaiting this gate — edit it by hand, or `[N]`"* and the gate shown again, since a revised
     approved plan would keep its approval unseen → log `▶ · <epic-id> · plan gate revise: <slice-ids> — <note>`, spawn
     `slice-planner` again for each named slice with the note and the plan to revise — a failed entry that has no plan
     file is planned fresh at its reserved ID and path, the note as context (step 2's model rule) — link a failed entry
     that now returns `PLANNED` (3), then back to 4 — whose 4b runs a `review-only` round.
   - **`[N]`** → log `■ · <epic-id> · plan gate: stopped, plans kept`, release the lock, and name the plan paths: edit
     them by hand, then `/craft:execute <epic-NNN> --autopilot` shows the gate again.

The master judges none of the plans' content — see *Who decides what* below. Esc during ap leaves what was written:
allocated IDs stay spent, linked plans await the gate, and a re-run plans only the entries still unlinked. A plan
written but not yet linked when Esc came has no entry: the re-run reports it as an `ORPHAN` and step 0 asks.

### Who decides what in an autopilot run

The master and `slice-builder` run on the execute tier (a0 item 2, `model-defaults.md`) and decide **only what a helper
reports**; judgment goes to a
deep-reason agent or to the human (design record §4, the master's condition). A decision this table does not list is
not the master's: it stops the run and asks.

| Decision | Made by | Read off |
|---|---|---|
| Which entries need planning, which slice runs next, resume or create | master | `epic-entry-link.sh resolve`, `execute-resume-state.sh` |
| Which slice-IDs to use | master | `.claude/plans/.next-id` |
| What a plan says — trigger, effect, test, sub-tasks, dependencies | `slice-planner` (deep-reason) | its sources; open questions as `NEEDS-HUMAN:` |
| Whether the gate is owed | master | `plan-gate-state.sh` |
| Whether the package holds together — overlaps, contracts, order, sizing | `plan-architect` (deep-reason) | the epic's open plans, its design record and archives |
| Whether to revise autonomously | master | the finding's route and round, the plan's `GATE=`, `plan-gate-state.sh` (`ARCH_AUTO_LEFT`) |
| Whether the package is right | **the human**, at the gate | the gate block, open plan-review findings included |
| Whether Phase 5 passed | `slice-builder` (execute tier), in its spawn | `verify-run.sh`'s result line (`/craft:test` → Subagent Mode 0a) |
| What a review finds, whether a fix holds | `code-reviewer` (deep-reason) | the diff and the plan |
| Loop back or escalate after a review | `slice-builder` (execute tier), in its spawn | `review-findings-state.sh` (`TRIP=`, `/craft:review` → Step 9) |
| Whether a debug attempt fixed it | `slice-builder` (execute tier), in its spawn | `verify-run.sh` against the frozen protocol |
| How the slice passed Phase 5, for the landed line | master, at a3 | the plan's `## Verification Evidence` |
| Whether the usage windows allow the next slice, or the next sub-task | master (a2, a3); `slice-builder`, in its spawn | `usage-state.sh` (`VERDICT=`) |
| Scope, blockers, direction | **the human** | the `⛔` stop |
| Merge into the trunk | **the human**, at a5 | the digest |

### The budget guard — `usage-state.sh` (a2, a3, a4)

The run must not start a slice the plan's 5-hour window cannot carry, nor go on past the weekly limit (D32, design
record §6). The master never judges the numbers: `scripts/usage-state.sh` reads them off the statusline tap and the
profile's `## Autopilot` limits and prints `VERDICT=go|stop` — its header defines the gates, the limits, the forecast
and the estimated and conservative modes, and is not restated here. Run it from the project root:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/usage-state.sh" --gate <before|after> --epic-plan <epic plan> [--slice <slice-id>]
```

- **`go`** → the run goes on — a `MODE=estimated` one too (the tap had no reading; the helper judged the last one
  against the lower `Budget-estimated` limit, slice-093), and a `MODE=conservative` one: its `after` gate then stops the
  run.
- **A `stop`** → print and log `⛔ · <epic-id> · budget: <REASON>` (the helper's `REASON=`, verbatim), release the lock
  and emit *Autopilot — stopped* with `budget` as its status. Nothing is undone: a stop before a slice leaves it
  unstarted, one after a slice leaves it landed. The human's step is the re-run — **when** depends on the stop, and
  *Autopilot — stopped* names it: a limit or overage stop → after the reset time `REASON` names; a stop with no reading
  (`MODE=conservative`, after a slice) → at once, or after wiring the tap when `UNKNOWN` starts with `no tap at`; a
  check that failed (no `VERDICT=`, a log check) → after fixing what it names.
- **No `VERDICT=` line** (the helper not found, a non-zero exit) → the same stop, logged
  `⛔ · <epic-id> · budget check failed: <ERROR= or a one-line cause>` — a guard that cannot judge stops the run.
- **The log check** — the forecast and every Δ are read from the `▶` and `✓` lines a2 and a3 write, so the master's
  carry of `LOG_FIELD=` into them is checked by command, not trusted (rules.md: what an agent must carry verbatim is
  checked by command). Right after writing either line run
  `bash "${CLAUDE_PLUGIN_ROOT}/scripts/usage-state.sh" --check-line <start|landed> --epic-plan <epic plan> --slice <slice-id> --expect "<LOG_FIELD>"`.
  `LINE_OK=yes` → go on. `LINE_OK=no`, or no `LINE_OK=` line → the same stop as a `stop`, logged
  `⛔ · <epic-id> · budget: log line not readable — <REASON>` (no `LINE_OK=` line: `<ERROR=` or a one-line cause`>`).
  Which block and what the human does depends on the check:
  - `start` → *Autopilot — stopped* for that slice. No correction is needed: the re-run writes a fresh `▶` line, and an
    earlier invocation's line never feeds a Δ. The human re-runs (after fixing the helper, when it gave no line).
  - `landed` → the slice has landed: *Autopilot — stopped after a landed slice*, or — after the epic's last slice —
    a5 runs as usual. The human corrects the `✓` line by hand (`usage-state.sh`'s header shows its shape) so its Δ counts.
  - When the gate before it gave no `VERDICT=` (the helper is broken), the line was never the cause: log the gate's
    `budget check failed: …` instead, as above.
- `WARN=` lines are printed, not logged; they never change what the master does.
- The builder runs the `during` gate itself, at every boundary of its spawn (`agents/slice-builder.md` → *The budget
  guard*); a2 reads its stop.

### The cache guard — `cache-guard-marker.sh` (every human stop)

A session that waits on the human keeps a prompt cache that expires after an hour, and a prompt that arrives after that
re-writes the whole context at the full input price (design record §7). The `UserPromptSubmit` hook
`hooks/cache-guard.sh` blocks such a prompt before any request is sent and names the restart; this section is how the
master arms it and what the stop prints. The hook's header defines when it blocks — the marker
`.claude/plans/.cache-guard`, its format, the threshold (`craft-profile.md` → `## Autopilot`), what passes — and is not
restated here. The master never writes the marker itself — the helper binds it to this session and reads the expiry off
the statusline tap:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/cache-guard-marker.sh" arm <epic-NNN> [--action '<what the human does>'] --project "<project-root>"
bash "${CLAUDE_PLUGIN_ROOT}/scripts/cache-guard-marker.sh" disarm --project "<project-root>"
```

`<project-root>` resolved to the absolute path, as A4's lock calls do: a Bash call has no `CLAUDE_PROJECT_DIR` and its cwd
can drift, while the hook reads the marker under the project the session started in.

- **Arm** as the last tool call of every turn that ends waiting on the human — and ask the question of such a stop as
  text with its full legend, never as an `AskUserQuestion` click: the guard sees a prompt, not a click
  (`skills/workflow/SKILL.md` → *Choice prompts*) — and print its `LINE=` verbatim as the last
  line of that turn's message — `Cache warm until HH:MM — answer later → <the restart>`, or `Cache expiry unknown — …`
  when the tap cannot say. The sites: the orphan question and the plan gate (ap), the a5 sign-off question, and every
  `⛔` stop after the lock is taken (a0 and the Pre-Assertions stop before anything ran, and their message is the restart
  already): <!-- craft:cache-guard arm --> write the log line first, as the log rule says; then make every other tool
  call the stop needs — the lock release where the stop releases it, a read of the plan's `## Blocker`, a check that a
  file exists; then arm, as the turn's **last** tool call; then print the stop's block with the line last. **Last** is
  part of the contract: the helper records the session's request count, and the hook blocks only while that count has
  not moved past the turn's final message — a tool call after the arm moves it one further, and the stop's own answer
  then passes unguarded. Once the session went on after the stop (the human answered, the run ended, other work
  followed), a late prompt passes on purpose (the hook's header).
- **`--action`** — at a stop whose next step is the human's, not the re-run (a2's Handoff, Failure and Held-at-start
  stops, not a budget stop: a scope decision, a debug protocol, a blocker), pass that step — the text the `⛔` line names
  as *what the human does*, one line, each `'` in it written `'\''` inside the single quotes. The helper puts it in front
  of the restart, in `LINE=` and in the hook's block reason. Without it the restart is the re-run alone; the restart's
  text is the hook's (`--restart`), never written here.
- **Disarm** <!-- craft:cache-guard disarm --> at the start of every invocation, right after the lock is taken — an
  earlier invocation's stop may have left it armed — and, in ap and a5, when the human's answer arrives. A builder
  spawn disarms it too (a2): a hand-back that met an armed guard after an hour would read the stale expiry as cold. The
  hook passes a hand-back by its markup as a second line of defence, not as the plan.
- **The restart meets A4's own-process question.** `/clear` keeps the Claude Code process, so at a stop that still holds
  the lock (the plan gate, a5) the re-run's A4 asks whether the run from this session still works — the human answers
  `[N]`, it ended.
- **A guard that cannot arm is never a stop.** `ARMED=no`, a non-zero exit or no output costs only a late re-write: print
  one line `⚠ cache guard not armed: <REASON, or the ERROR=>` — and `LINE=` when the helper still gave it — and go on
  with the stop as it was.

### a1 — Run-start briefing (once per invocation, before its first slice step — a2's spawn, or a3 for a slice resumed at `committing`)

Run the briefing helper from the project root and print its stdout **unchanged** — every line, none added, reworded,
reordered or dropped. The helper prints the whole block (Output Format → *Autopilot — briefing*; its header defines it,
this file does not): where the run builds, that the checkout is occupied, the slice order as step 1c found it, where
the run stops for the human, how to stop and how to resume:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/autopilot-briefing.sh" --trunk <trunk> "<epic-plan>"
```

Then log `▶ · <epic-id> · run started`. It is the whole block every time, also right after ap showed the plan gate in
this invocation: the gate relays the same output, and a1 does not decide what the human has already read. On an
`ERROR=` (a non-zero exit, nothing on stdout) the run has no briefing to show, and starting slices without one is the
defect this step closes: print and log `⛔ · <epic-id> · briefing failed: <reason>` — the `ERROR=` text as the reason —
release the lock and stop; `run started` is not logged, so the log gate refuses every slice step of a stray
continuation anyway.

**Every invocation, a re-run included** — slice-056's probe 3 re-ran without the briefing. The log helper holds it: a
slice step (a2's `▶` line, a3's `✓` line) is refused with `ERROR=gate:no_run_started` until the log holds this
invocation's `run started` — one at or after the lock's `SINCE=`. A refusal means a1 was skipped: emit the briefing,
log `run started`, then write the refused line again. Any other `gate:` error (the lock not held for this epic) stops the
run as *The Autopilot Log* says.


### a2 — Build a slice: s2 with a foreground builder

Replaces s2's *Delegate Phase 4–8* bullet — the master never runs the phase commands itself. Before the spawn run the
budget guard's `before` gate (above); a stop ends the run there. A `go` with `MODE=conservative` → print its `REASON`
once, before the spawn, so the human knows this run stops after this slice (the `▶` line's `usage unknown` is the
record); a `go` with `MODE=estimated` → print its `REASON` once too (the run goes on, judged on the last reading).
Otherwise — and then — log
`▶ · <slice-id> · slice <k>/<n> "<title>" — <create | resume at <Status>> · <LOG_FIELD>` — the slice-ID
as its ID, the budget helper's `LOG_FIELD=` verbatim as the text's **last** ` · ` field (`five_hour <p> % until
<HH:MM>`, `five_hour ~<p> % until <HH:MM>` from the last reading, or `usage unknown`): a3's `after` gate reads the slice's Δ five_hour from it — then run the budget guard's
log check (`start`), and only then print the line. For `ACTION=create` nothing is set up: the checkout is already on
the epic branch.

Disarm the cache guard first <!-- craft:cache-guard disarm --> (*The cache guard*). Spawn `slice-builder` via `Task` exactly as step 5 does — the model settled per step 5's model bullet (`step-5-spawn`), the slice plan as
its target — with the **main checkout** as its working directory and the note that this is an autopilot run on
`<epic-branch>` (the agent's *In an autopilot run* paragraph). No worktree is created and no `.primed` marker is
seeded: this checkout is already primed.

- **The spawn must return in the foreground.** The Agent result is final (`completed`). If it came back launched in
  the background instead, do not start anything else: wait for the builder's report, then stop the run as below with
  `⛔ … background spawn — check CLAUDE_CODE_DISABLE_BACKGROUND_TASKS`.
- **Classify the outcome** as step 6 does — its four states, the live marker read with `handoff-marker-state.sh .`
  in the main checkout. **A budget stop** is Held: the builder's paused line carries `reason=budget` and the guard's
  `REASON`, no marker was written and the plan is still at its execution status → print and log
  `⛔ · <slice-id> · stopped: budget — <REASON>` — this one `⛔` line, not the Handoff line below — then release the lock
  and emit *Autopilot — stopped* with status `budget`. The human's step is only the re-run, as the budget guard's
  stop bullet says (step 1c resumes the slice, its work still uncommitted in this checkout). **Success** (`Status: committing`) → a3.
  **Handoff, Failure, Held at start** → stop the run:
  print and log `⛔ · <slice-id> · stopped: <marker Status or plan Status> — <what the human does>`, release the lock and
  emit *Autopilot — stopped*. What the human does is what step 8 says for a stopped slice, run in the main checkout
  (no `/craft:checkout`: the slice is built here). A slice stopped at `blocked` shows its plan's `## Blocker` below the
  `⛔` line, as written — for a review the ping-pong breaker tripped (`references/review.md` → Step 9) that is the
  escalation package, at most 15 lines. Name a file for the human to remove or edit only after checking,
  in this invocation, that it exists — slice-049's human test was sent to remove a file that was already gone — and
  never the lock: its only human path is A4's `release --force` line; afterwards `/craft:execute <epic-NNN> --autopilot` resumes it —
  step 1c reads it as `ACTION=resume`. Every stop this bullet classifies arms the cache guard <!-- craft:cache-guard arm -->
  after its `⛔` line is logged, the lock released and every other tool call of the stop made — as the turn's last tool
  call, before the stopped block is printed (*The cache guard*) — a Handoff, Failure or Held-at-start stop with
  `--action '<what the human does>'`, the same text as its `⛔` line; a budget stop without one (its step is the re-run).

### a3 — Land the slice on the epic branch: s3 at Level 2

**First, record the slice for the human** — every slice that reaches a3, from a2's Success or from s2's resume at
`committing`, and before `/craft:commit` closes its plan:

1. **How Phase 5 was passed.** Read the slice plan's `## Verification Evidence`. Its last round counts as *verified by
   command* when it is a full run — its heading carries no ` · only:` (a subset round of the debug loop never
   counts, and a full run always follows it) — its result line reads `- result · pass · <p>/<n> checks passed` **and** no review loop-back came after
   it: its heading carries `review rounds: <N>` (the review rounds the plan held when it ran), and no
   `**Review round <R> → loop-back to Phase 4**` decision in the plan has `<R>` greater than `<N>` — a pass before a later
   loop-back never saw the code that lands. A heading without `review rounds:` counts only when the plan holds no
   loop-back decision at all. Otherwise Phase 5 was passed by the human (`[W]`). Hold the phrase for the landed line:
   `verified by command (<p>/<n>, run <r>, <round datetime>)` or `Phase 5 by you ([W])`.
2. **The demo block** — skip it when `## UX Demo Script` already holds a `### <slice-id> —` block (a re-run). Otherwise
   append it as the last lines of that section, never rewriting an earlier block. A missing section goes directly above
   `## Autopilot Log`, or at the end of the file. On the first append, drop the section's `(no slices landed yet)` line
   (or an older `(no slices verified yet)`):

   ```
   ### <slice-id> — <title>
   - Trigger: <the slice plan's ## Trigger, verbatim>
   - Try this: <the steps `/craft:test` 5a derives from that trigger — its Demo-Setup table: the click sequence, the
     exact command, the request, …>
   - Expected: <the slice plan's ## Effect, verbatim>
   - Checked by: <the verify block's check names, comma-separated — or "none">
   - Phase 5: <the phrase from 1>
   ```

Then land it. Run `/craft:commit` following its **Autopilot Mode** section: the split without confirmation,
every decision `[K]`, the commits and the archive on the epic branch, the plan closed, and no landing step — the epic
branch **is** the landing. **Any** `/craft:commit` stop — a pre- or post-assertion, a failing `git commit` (a
pre-commit hook), a Step-7 failure — stops the run like a Handoff (a2). Only when `/craft:commit` completed, run the
budget guard's `after` gate with `--slice <slice-id>`, then log
`✓ · <slice-id> · landed on <epic-branch> (<first>..<last>) · <the phrase from 1> · <LOG_FIELD>` — one
`✓` per landed slice, the slice-ID as its ID, the budget helper's `LOG_FIELD=` (`Δ five_hour <+n|?> %`) verbatim as the
text's **last** field: the forecast of every later `before` gate is the mean of these. No `LOG_FIELD=` line → write
`Δ five_hour ? %`, and check against that. Run the budget guard's log check (`landed`), then print the line. Hold the
`after` gate's `VERDICT=` for a4.

### a4 — No halt between slices: s4

Replaces s4. **First the budget:** when a slice of the epic is still to build, a3's `after` verdict `stop` (or no
`VERDICT=` line) stops the run as the budget guard says — with the *stopped after a landed slice* block — without any reading, not even
a last one, the run stops after every slice (conservative mode), and the human's re-run is the answer. After the epic's last slice it does not stop: a5 follows.
Without a halt, **run the step-1c helper once more** — the same command, `--slices-from <epic-plan>` and no slice
list — the slice just landed now reads `ACTION=skip` — and act on it exactly as step 1c does. **A `RESULT=conflict`
or a helper that cannot run stops the run here** — log `⛔ · <epic-id> · re-run state: <each conflict's SLICE and REASON,
or RESULT_REASON, or the ERROR=>`, release the lock and emit *Autopilot — stopped after a landed slice* with status
`re-run state` and step 1c's fix for each REASON — it replaces step 1c's abort message here — and never
goes on to a5: a5 is reached only from s1, over lines that read `RESULT=ok` (slice-057's probe 1 read a conflict and
went on to a5). Then go back to s1 with those fresh lines; the step-1c lines from before the landing still name the landed slice
`resume`, and s1 would pick it again (slice-049 review R1). s1 sends the run to a5 once every slice has landed. (s0
does not apply: an autopilot slice never waits on a PR.) s1's stop on a held slice is a stop like a2's: log it `⛔`.

### a5 — Epic end: digest and sign-off

Replaces s5. Every slice of the epic now reads `ACTION=skip`. **The digest is generated, never written** — run the
helper `scripts/epic-digest.sh` from the project root,

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/epic-digest.sh" "<epic-plan>"
```

and print its stdout **unchanged**: every line, in order, nothing added inside it, nothing left out, no summary in its
place. That output is the *Autopilot — epic complete* block; what it holds is defined once, in the helper's header.
slice-056's probes wrote this block from context: the candidates paraphrased, the demo script retold, a verification
dated `2021-…`. The human decides here whether a candidate becomes a later slice. An `ERROR=` (a
non-zero exit) stops the run instead: print and log `⛔ · <epic-id> · digest failed: <reason>` and release the lock —
nothing was asked, nothing merged.

Then — **the lock still held** — log `▶ · <epic-id> · sign-off asked`. The log helper checks that the line landed, so
its exit 0 **is the check by command** before you ask. Any other exit — the write was refused or never landed (a human
test's auto-mode classifier denied it, slice-057 BUG-1) — stops the run instead: print
`⛔ · <epic-id> · sign-off not logged: <ERROR=>` — printed only, the log is what failed — and release the lock —
nothing was asked, nothing merged. Otherwise arm the cache guard <!-- craft:cache-guard arm --> (*The cache guard*) and ask, Level 0 <!-- craft:choice typed --> — the question's last
line is the helper's `LINE=`. The UX demo script is the product-feel check the verification did not replace: walk it
before you answer.

```
Merge <epic-branch> into <trunk>?
  [Y] yes — direct: git checkout <trunk> + git merge --no-ff <epic-branch>;
            pull-request + Protected-main: push <epic-branch> and open the PR (you approve and merge on GitHub)
  [N] no  — leave <epic-branch> as it is; nothing else changes
```

Only the human's answer ends the run, and it disarms the cache guard first <!-- craft:cache-guard disarm -->. Each answer writes its `■` line, **checks it by command** — the
log helper's exit 0 — and **then** releases the lock (step 1). An answer whose action
failed writes the `⛔` line its bullet names instead, checked the same way, and the run stops there. A `■` or `⛔` line
that did not land stops the run with the lock **held** — the one exception to step 1's release on an abort: print
`⛔ · <epic-id> · not logged — run this once the cause is fixed:` — printed only, the log is what failed —
then the refused log call, then A4's `release --force` command, each as its own code block, both paths resolved — the
answer it records has been acted on or attempted, and the log must say so before the lock is released. P4 then reports
the held lock; that is expected, and the calls above are the remedy. Every `<reason>` in an a5 line is one line — the
error's first line — since the log helper refuses a text with a line break (*The Autopilot Log*).

- **[Y], `direct`** → `git checkout <trunk>` then `git merge --no-ff <epic-branch> -m "Merge <epic-NNN>: <epic title>"`.
  A conflict: surface it, never resolve it, and log `⛔ · <epic-id> · merge into <trunk> conflicted`; the checkout is
  left on `<trunk>` mid-merge, and the human chooses the way out — `git merge --abort`, then a re-run asks again; or
  resolve, `git commit`, and log `■ · <epic-id> · merged into <trunk>` with the log helper's call — print that call as its
  own code block, the plugin root resolved, since the human's shell has no `${CLAUDE_PLUGIN_ROOT}`. Otherwise log
  `■ · <epic-id> · merged into <trunk>`, then release the lock, and end with `Recommended next: /craft:commit` — it closes
  the epic (its Epic-close mode, D37).
- **[Y], `pull-request` + `Protected-main: yes`** → `git push -u origin <epic-branch>`, then
  `gh pr create --base <trunk> --head <epic-branch> --title "Merge <epic-NNN>: <epic title>" --body "$(printf '~~~~~~\n'; bash "${CLAUDE_PLUGIN_ROOT}/scripts/epic-digest.sh" "<epic-plan>"; printf '~~~~~~\n')"`
  — the body is the helper's output, generated again and never retyped, fenced so that GitHub keeps its lines and
  indents. A failed push or `gh pr create`: log
  `⛔ · <epic-id> · PR not opened: <reason>`. Otherwise log `■ · <epic-id> · PR #<N> opened`, then release the lock, and end with
  `Recommended next: /craft:commit — adds <epic-NNN>'s record to PR #<N>; approve the PR after that` — its Epic-close
  mode puts the epic's decisions, archive and plan removal on the epic branch the PR carries (D39), so they reach the
  trunk with the one approved merge. A push after an approval can dismiss it, hence the order.
- **[N]** → log `■ · <epic-id> · complete, not merged`, then release the lock.

**No answer is no answer.** When the session ends at the question — the human closes it, a `-p` run is over — nothing
more is written: no `■` line, the lock stays `held`, and the Post-Assertions have not run (they follow an answer). A
`▶ … sign-off asked` line with no `■` or `⛔` line after it is exactly that state. A re-run of `/craft:execute <epic-NNN>
--autopilot` finds every slice `ACTION=skip`, comes straight back here and asks again; its lock step takes the ended
session's lock over (`execute-lock.sh`'s takeover rule — the owner no longer runs). Never log `■` for a question
nobody answered, and never release the lock before the answer: a later `[Y]` would merge unlocked (slice-056's probes 3
and 4 did both).

The epic plan stays in `.claude/plans/` when the run ends — the run itself never closes the epic. After a `direct`
merge, `/craft:commit` does (its Epic-close mode, D37): the epic's decisions, its archive, its plan and its
branch. After a PR it does too, in two passes (D39): the first adds that record to the open PR, the second runs after
the GitHub approval and merges. After `[N]` it does not.

---

## Post-Assertions

Run P1–P7 (`p1` … `p7`) after the procedure completes. P1 and P3 apply to the parallel worktree path only; P5 to the in-place path; P6 to the sequential epic path; P7 to an autopilot run. Any failure → warn loudly. No auto-rollback.

---

## Sections

The assertions, the parallel worktree path (steps 1–10), the in-place path, the sequential epic path, the
post-assertions and the output formats live in `references/execute.md`, one anchored section each. Read the ones your
path runs (step 1b), in this order, each whole right before you run it, and follow it:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/reference-section.sh" "${CLAUDE_PLUGIN_ROOT}/references/execute.md" <anchor>
```

In CRAFT's own repo, with the plugin root unresolved, `<project-root>/` for both. A plugin-root placeholder inside a
section is not filled in: use `${CLAUDE_PLUGIN_ROOT}`. `ERROR=` → `grep -n 'craft:anchor <anchor>'` in that file, then
`Read` offset / limit through the section's heading to the next heading or anchor. The autopilot run below borrows
`step-1c`, `sequential`, `s0` … `s5`, `step-5` / `step-5-spawn`, `step-6` … `step-6-merge`, `step-8`, `p2`, `p4`, `p7`,
`output-autopilot`, `output-stops` and `error-handling` / `error-handling-more` — read each where its text names the step.

- `pre-a1` — onboarded
- `pre-a2` — target plan exists
- `pre-a3` — working tree clean
- `pre-a4` — no concurrent run
- `pre-a5` — manifest readable
- `pre-a6` — DAG resolvable
- `pre-a7` — epic mode
- `step-1` — take the lock (every path, first)
- `step-1c` — read what an earlier run left
- `step-2` — trust the worktree base (parallel)
- `step-3` — the epic worktree
- `step-4` — the runnable frontier
- `step-5` — spawn slice-builders
- `step-5-spawn` — before spawning: the model
- `step-6` — collect outcomes
- `step-6-success` — each success: commit, read back
- `step-9` — review checkpoint: read it before each merge `step-6-merge` makes
- `step-6-merge` — merge, then loop
- `step-7` — surface handoffs
- `step-8` — epic- or slice-ready
- `step-10` — release the lock: after `p1`–`p3`, before `p4`
- `in-place` — the in-place path
- `i1` — slice branch
- `i2` — Phase 4 in place
- `i3` — halt before Phase 5
- `sequential` — the sequential epic path (and the autopilot run's base)
- `s0` — resume a mid-landing slice
- `s1` — order and tie-break
- `s2` — build one slice
- `s3` — land it
- `s4` — halt between slices
- `s5` — epic complete
- `p1` — worktrees exist
- `p2` — plan statuses
- `p3` — epic-branch merges
- `p4` — lock released
- `p5` — in-place halt
- `p6` — sequential landing
- `p7` — autopilot end
- `output-format` — output: epic, lone slice, in-place
- `output-sequential` — output: sequential epic
- `output-autopilot` — output: autopilot
- `output-stops` — output: aborted, review checkpoint
- `error-handling` — when a step fails
- `error-handling-more` — interrupts and `/craft:pause`, P1–P4 failures, autopilot stops

---

## What This Command Does NOT Do

- It does **not** plan — outside an autopilot run. Run `/craft:plan` (slice) or `/craft:epic` (epic) first. (An autopilot run plans an epic's unplanned entries in **ap**, behind the plan gate.)
- It does **not** merge the epic-branch (or lone-slice-branch) into `main`. `/craft:commit` does that, after user review. The one exception is an autopilot run's a5, and only on the human's `[Y]`.
- In an **autopilot run** it does **not** remove a human stop, run the phase commands in the master, judge a plan's content (the planners and the human at the gate do — *Who decides what*), build anything the plan gate has not approved, write `intent.md` / `rules.md`, push anything but the epic branch on a5's `[Y]` under protected main, or close the epic plan.
- It does **not** clean up worktrees. `/craft:archive` (Phase 9) does that after the user has confirmed merge-to-main.
- It does **not** auto-resolve Heavy + needs-rethinking findings. Those escalate to the user via Handoff.
- It does **not** modify `intent.md` or `rules.md`. Architectural decisions surfaced inside a slice live in that slice's `## Decisions Made During This Slice` for Phase 9 promotion.
- It does **not** push to remote. No `git push` happens here — that is a separate user step.
- In **in-place** mode (single-slice) it does **not** create a worktree, does **not** auto-commit, and does **not** run past Phase 4 — it halts before Phase 5 and hands off to `/craft:release`. An **epic** target follows its `Epic Mode` regardless of `Execution → Mode` (A7), running in place via `Epic Mode: sequential`.
- In **sequential epic** mode (`Epic Mode: sequential`) it does **not** create worktrees or an epic-branch, and does **not** run slices in parallel — it lands the epic's slices one-by-one in place and halts for review between slices (resume by re-running `/craft:execute <epic>`). Each slice lands per the Merge Workflow: committed directly on the trunk (`direct`), or via its own approved PR that the human merges through the "Freigabe ≠ Merge" gate (`pull-request` + `Protected-main: yes`), with the local trunk synced after each merge.
