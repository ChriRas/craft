---
description: Phase 3 — plan a new vertical slice. Dialogically forces the three universal questions (trigger / observable effect / test strategy) and writes a slice plan file.
argument-hint: "<feature-or-slice-name>"
allowed-tools: ["Bash", "Read", "Write", "Glob"]
---

# /craft:plan — Plan a New Vertical Slice

## Purpose

Open Phase 3 of the workflow: break the next chunk of work into a vertical slice that is end-to-end testable, minimal, self-contained, and standalone-experienceable.

This command is a **durable-state mutation** (writes a slice plan file, bumps the slice counter, and links an epic entry to the new slice-ID when the slice refines one) and follows the Pre/Post-Assertion pattern documented in `skills/workflow/SKILL.md`. The three universal questions from Phase 3 are non-negotiable — every slice must answer them before any code is written.

---

## Pre-flight

> **Ensure-primed gate** — before the checks below, if the session marker `.claude/plans/.primed` is absent, emit *"Session not primed — running /craft:prime first"*, run `/craft:prime` (it loads project context, verifies the required tools, and writes the marker), then resume this command. Silent no-op when the marker is already present. Defined in `skills/workflow/SKILL.md` → **Session Priming Gate**.

### Step 1 — Hold project knowledge

- Run the knowledge index — `bash "${CLAUDE_PLUGIN_ROOT}/scripts/knowledge-index.sh" --project "<project-root>"` (in CRAFT's
  own source repo: `scripts/knowledge-index.sh`) — and hold its output for the dialogic phase: the `HEADING=` lines name
  every `##` section of intent.md, rules.md and roadmap.md with its line; the `SECTION=` text (rules.md's Tabus and Code
  Conventions) is the part every plan must respect. Read a section by its range, in pieces of about 50 lines (`Read`
  offset / limit), when the dialog needs it — the Architectural Decisions before a design question, the Non-Goals before scoping, a `SECTION_RANGE=` at
  once — never a knowledge file whole: context-mode cuts one output above about 4 KB. The helper not found → read
  those sections by `grep -n '^## '` ranges instead.

This step is non-fatal on read errors — the Pre-Assertions decide whether to abort. Pre-flight only loads what is needed.

---

## Pre-Assertions

Run all four. Any failure stops the command before any file is touched.

### A1 — Project is onboarded

The index from Step 1 decides it: `ERROR=.claude/project/<intent|rules>.md missing …`, or a `KNOWLEDGE=` line for either
with `BYTES=0`, fails A1. Any other `ERROR=`, or the helper not found: test both files with `test -s` instead.

Failure → abort:

```
Project is not onboarded (intent.md and/or rules.md missing). Run
`/craft:onboard` first, then re-run /craft:plan.
```

### A2 — Slice template available

Confirm `Read`-ability of `${CLAUDE_PLUGIN_ROOT}/templates/slice-plan.md.template`.

Failure → abort: *"Plugin template `slice-plan.md.template` missing at `<path>`. The CRAFT install may be corrupted — re-install the plugin."*

### A3 — Plugin manifest readable

`Read` `${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json`. Must parse as JSON and contain a `version` string.

Failure → abort: *"Plugin manifest unreadable — version cannot be recorded in slice frontmatter. Re-install the plugin."*

### A4 — Slice counter consistent

- `Read` `.claude/plans/.next-id`. If missing, treat the next ID as `001` (allowed; the procedure will create it).
- If present, the file content must parse as a positive integer. If it does not (corrupted), abort:

  ```
  ⚠ .claude/plans/.next-id contains a non-integer value: "<content>".
     /craft:plan will not guess. Inspect the file manually or reset it to one
     above the highest slice-NNN found anywhere: plan files, slice archives
     (.claude/project/slices/) and the slice-IDs in epic plans' decomposition
     entries — an ID handed out twice would revive a dead epic link.
  ```

---

## Procedure (Autonomy Level 1)

The command argument is the feature or slice name. If absent, ask: *"Which slice should we plan? Short name in 3–6 words."*
<!-- craft:choice --> Offer two or three names derived from the context as `AskUserQuestion` options ("Other" takes the user's own); where the tool is not available or nothing meaningful can be derived, ask as text.

Derive `<slug>` from the name: lowercase, hyphenated, no whitespace.

If a file `.claude/plans/slice-*-<slug>.md` already exists, append `-2`, `-3`, etc., to the slug to avoid collision.

### 1. Trigger question

Ask, dialogically:

<!-- craft:choice --> Ask it with `AskUserQuestion`: the likeliest triggers for this project as options (at most four of the list below, grouped if need be), "Other" takes the user's own; where the tool is not available, print the list as text.

> What is the external trigger for this slice? Pick one or describe yours:
> - User interaction (click, gesture, voice)
> - CLI invocation (command + args)
> - API call (HTTP / RPC / library function)
> - Event (queue message, webhook, cron)
> - File / data drop (input file appearing in a folder)
> - System state change (timer, threshold)

Capture the answer verbatim.

### 2. Observable-effect question

Ask:

<!-- craft:choice --> Ask it with `AskUserQuestion`: the likeliest effects for this slice as options (at most four of the list below), "Other" takes the user's own; where the tool is not available, print the list as text.

> What is the observable effect when this slice succeeds? Pick or describe:
> - UI update (text, color, position, new element)
> - Stdout / log line
> - HTTP / function response
> - Persistent state change (DB row, file written)
> - Side effect (email sent, message published, deployment triggered)

Capture verbatim.

### 3. Test strategy question

Ask:

> How will we test this end-to-end? The test must exercise from the trigger to the observable effect.
> - Test runner / framework to use
> - What setup is needed before the test runs
> - What the assertion looks like (one line of pseudo-test)

Capture verbatim. The test strategy is **committed before any code is written**.

If the user cannot articulate a test strategy, push back per Error Handling — do **not** write a plan with an empty test section.

### 3a. Does the slice touch a page? (every slice)

Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/ui-paths-state.sh" pack --project "<project-root>"` (in CRAFT's own source repo:
`scripts/ui-paths-state.sh`, which defines every line) — also when you believe the slice has no page: a forgotten page is
what this step is for. A slice that will change a file under a `UI=` path (and no `NOT=` path) needs a visual block — a3
holds one that lands without; compare once more when step 4 has named the files. With such a block:

- `ASSETS=` other than `none` → the check `- check assets :: exit=0 :: <command>` goes first in the verify block, after the
  pack's `references/ui.md` and the project's own scripts (the existing toolchain wins). **Never as the only check**: a
  verify block passes Phase 5 of an autopilot run without the human (D35), so it also needs a check that asserts the
  effect. Without one write no verify block — name the build command as a sentence in `## Test Strategy`.
- `SEED=` → the default place for a `seed:` file (3b).
- `LAYOUT_TEST=` → name the tool in one line as a recommendation, never installed and no sub-task unless the human asks.

A change to such a file that nobody can see (a renamed variable) → ask
<!-- craft:choice content --> with `AskUserQuestion` — the content in the question text: the files and the reason —
(release it / check the page all the same; where the tool is not available, as text); only on a release write the line
`- no visible change :: <reason>` into `## Test Strategy`. Another `DECL=` than `ok`: only the plan counts (`malformed`:
say its `REASON=`).

### 3b. Demo steps and their data (a slice with pages)

When the slice changes what a page shows — its `## Test Strategy` gets a `<!-- craft:visual -->` block — draft the steps
the human will try, each with the data it needs, for a `<!-- craft:demo -->` block in `## Test Strategy` (the grammar,
`none` / what exists / `missing:` / `seed:`, is defined once, in the header of `scripts/demo-steps-state.sh`; D44 →
*Test data*). Name what the project's seed or fixtures already hold. For each step whose data does not exist, ask:
<!-- craft:choice content --> with `AskUserQuestion` — the content in the question text: the step and the data it lacks —
(generate it / it exists — the human names it / leave it `missing:`); where the tool is not available, ask as text. On
*generate*, ask as text which variations and which seed file: data that hangs together as a business case (a payment
with its receipt, a booking with its customer), no meaningless mutations. Write `seed: <business case> → <file>` and add
the sub-task `Seed: <business case> → <file>` in step 4 — without it the step stays open. A slice without pages skips
this step.

### 4. Sub-task decomposition

Ask the user, or propose draft sub-tasks based on the trigger / effect / test answers. Sub-tasks should be small enough to bundle individually (≤ a logical work block).

Each sub-task is a single bullet under `## Sub-Tasks`. Use `- [ ]` for unchecked.

<!-- craft:choice content --> Confirm a proposed list with `AskUserQuestion` — the content in the question text — (accept as it stands / change it — the change is asked as text); where the tool is not available, ask as text.

### 5. Optional: rough UI / interaction sketch

For UI-bearing slices, ask: *"Do you have a sketch or wireframe? You can describe it in words or paste a path to an image."* Capture if provided.

### 5b. Optional: dependency declaration

Ask:

<!-- craft:choice --> Ask it with `AskUserQuestion`: "Independent" plus the open slices that look like prerequisites as options, "Other" takes a typed list of slice-IDs; where the tool is not available, ask as text.

> Does this slice depend on other slices that must finish first? Pass a comma-separated list of slice-IDs (e.g., `slice-005, slice-007`), or leave empty if independent.

The answer fills the `Depends-On:` frontmatter field. Default is `[]` (no dependencies — runs in parallel with other independent slices under `/craft:execute`). The list must reference plans that exist in `.claude/plans/` or `.claude/project/slices/`; unresolved references are rejected with a prompt to fix or remove them.

### 5c. Epic entry

Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/epic-entry-link.sh" candidates` from the project root. It lists the entries a
slice may be linked to, and any epic-plan lines it could not read as entries — the output lines and which entries
those are, and what an entry is, are defined in that helper's header.

- `IGNORED_COUNT` above 0 → name each `IGNORED` line in one line before anything else (*"`<EPIC_PLAN>` line `<n>` is
  not read as an entry: `<text>`"*) — `/craft:execute` A6 rejects that epic until it is fixed, and an unclosed fence
  there can hide every entry.
- `CANDIDATE_COUNT=0` → no entry to offer: skip the question (after the `IGNORED` lines, if any).
- The helper cannot run (non-zero exit, no `CANDIDATE_COUNT=`) → say so in one line (*"epic entries could not be read —
  this slice is planned without an epic link"*) and continue without a link.
- Otherwise ask, with the candidates as a numbered list plus a *none* choice. <!-- craft:choice --> Ask it with `AskUserQuestion` (one option per selectable candidate, at most three, grouped by epic if need be, plus *none*); where the tool is not available, the numbered list below as text. An entry with `LINK=<id>` was linked to a
  slice that no longer exists — show it as such. An entry with `DUP=yes` shares its short-name with another entry, and
  `link` refuses both until one is renamed — list it as not selectable, with that reason. Say that entries linked to a
  slice that is still open are not listed:

  > Does this slice refine an entry of an epic's `## Slice Decomposition`? Pick one, or none.
  > (Entries already linked to an open slice are not listed.)
  >   [1] epic-<NNN> · `<entry>` — <intent>
  >   [2] epic-<NNN> · `<entry>` — <intent>   (was <id>, aborted)
  >   –   epic-<NNN> · `<entry>` — <intent>   (shares its name with another entry — rename one first)
  >   …
  >   [N] none — a stand-alone slice

  Hold the chosen `EPIC_PLAN` and `ENTRY` for step 8b. *None* → no link.

### 6. Allocate slice ID

- Slice ID = value from `.claude/plans/.next-id` (or `001` if the file is missing), zero-padded to 3 digits.
- Hold the ID and the next-counter value in memory; both will be written atomically in step 7.

### 7. Generate the plan file

Use `templates/slice-plan.md.template`. Substitute:

<!-- craft:writes status=planning -->

- Title from `<feature-or-slice-name>`
- `Slice-ID: slice-<NNN>`
- `Started: <ISO date>`
- `Phase: 3`
- `Status: planning`
- `plugin-version: <from plugin.json>`
- Trigger, effect, and test answers in their sections
- Sub-tasks
- UI sketch reference (if any)
- `Depends-On: <list>` frontmatter (default `[]` from step 5b)
- Empty placeholders for `## Active Rule Overrides`, `## Bugs`, `## Verification Protocols`, `## Bug Fix Attempts`, `## Decisions Made During This Slice`

Write to `.claude/plans/slice-<NNN>-<slug>.md`.

### 8. Increment slice counter

Write the next integer back to `.claude/plans/.next-id`. If the file did not exist before, create it now with the value `2` (since slice `001` was just written).

### 8b. Link the epic entry

Only when step 5c chose an entry. The slice-ID exists now, so write it into the entry — this is what lets
`/craft:execute` A6 still resolve the entry after the slice has landed and its plan is gone:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/epic-entry-link.sh" link "<EPIC_PLAN>" "<ENTRY>" slice-<NNN>
```

Run it from the project root (plan paths are relative to it). Whenever a command from this step is shown to the user,
print it with the plugin root resolved to its absolute path — their shell has no `${CLAUDE_PLUGIN_ROOT}`.

- `RESULT=linked`, `RESULT=relinked` (it replaced the dead ID named in `REPLACED=`) or `RESULT=unchanged` → note the
  epic plan in the output: it is modified. Nothing commits it — in a project that tracks its plans, the human commits it
  along with this slice's plan before `/craft:execute`, whose step 1c compares the epic plan with the trunk.
- `ERROR=` → the slice plan stands; surface the error with the guidance for its reason:
  - `entry_not_found` — the entry was renamed or removed meanwhile: run `candidates` again and link under its current
    short-name, or keep the slice stand-alone.
  - `entry_linked_elsewhere` — another live slice already claims that entry: two slices cannot share one entry. Keep
    this slice stand-alone, or `/craft:abort` the other one first and link again.
  - `slice_already_linked` / `slice_linked_in_other_epic` — an entry already carries this brand-new slice-ID, so the ID
    was handed out twice (a reset `.next-id`) and that entry's link is stale. `/craft:abort` this new slice, set
    `.next-id` above every slice-ID in plans, archives and epic entries (A4), and plan it again.
  - `slice_not_found` — this slice's plan is not where the helper looks (renamed, or several plans carry the ID):
    fix the plan file, then link again.
  - `entry_ambiguous` — two entries share the short-name; the human renames one in the epic plan, then link again.
  - `epic_plan_unreadable` — the epic plan was moved or removed meanwhile: run `candidates` again and pick the entry
    where it now lives, or keep the slice stand-alone.
  - `epic_plan_unwritable:<epic-plan>:read_only` — the epic plan is not writable: the human fixes its permissions,
    then link again. Nothing was changed.
  - `epic_plan_unwritable:<epic-plan>:copy_failed:<file>` — the copy over the epic plan failed part-way, so it may be
    damaged: `<file>` holds its complete new content — restore the epic plan from it.
  - any other `epic_plan_unwritable` (or a helper that cannot run) — nothing was changed; re-run the same command.

  Until linked, `/craft:execute` A6 rejects the entry — outside an autopilot run; in one, **ap** would plan the entry
  again and first asks about this plan as an `ORPHAN`. Do not edit an entry's slice-ID by hand around the helper.

### 9. Durable Capture — close the loop before finishing

Apply the **Durable Capture** principle (`skills/workflow/SKILL.md` → Knowledge Model →
Durable Capture): *chat is not storage.* Before this command finishes, sweep the planning
dialog for any material insight that surfaced but is not yet written to disk —
architectural or product decisions, trade-offs weighed, scenarios or edge cases
enumerated, a domain model or matrix sketched — and route each to its durable home:

- A decision or trade-off scoped to **this slice** → the plan's `## Decisions Made During
  This Slice` section.
- **Cross-cutting design knowledge** (a domain model, scenario catalog, matrix — anything
  spanning more than this slice) → a focused file under `.claude/project/design/`, and
  note the pointer in the Decisions section so the link is not lost.

**Do not end a planning turn leaving material insight only in chat.** If nothing of
lasting value surfaced beyond the three universal questions, this step is a no-op — say so
explicitly rather than skipping silently.

---

## Post-Assertions

Run all seven after the procedure completes. Any failure → warn loudly, surface to the user, do **not** pretend success. No auto-rollback.
P7 is the exception: it only warns — an open demo step can be the human's own choice in step 3b — so the closing output
stays a success, naming the open steps.

### P1 — Plan file exists with valid frontmatter

- `Read` `.claude/plans/slice-<NNN>-<slug>.md`. Must exist and be non-empty.
- Frontmatter must contain `Slice-ID: slice-<NNN>`, `Status: planning`, `Phase: 3`, `Started:` (ISO date), and `plugin-version:`.

Failure → *"⚠ Plan file missing or malformed at `<path>`. Inspect manually before continuing to /craft:build."*

### P2 — Required sections present

The plan file must contain every `## ` section header of `templates/slice-plan.md.template` (the
template A2 read) — from `## Goal` through `## Pause Note`, including the sections later phases fill
(`## Recap Draft`, `## Review Findings`, `## Blocker`, `## Handoff`, `## Pause Note`). The template is
the one list; do not check a copy of it.

Failure → *"⚠ Plan file is missing required sections: `<list>`. The template may be malformed or the substitution failed."*

### P3 — Trigger / Effect / Test sections non-empty

The three universal-question sections must each contain user-captured content (not the template placeholder).

Failure → *"⚠ One or more of Trigger / Effect / Test sections is empty. The plan was written, but Phase 3 is not actually answered. Edit `<path>` before /craft:build."*

### P4 — Counter incremented

- `Read` `.claude/plans/.next-id`. Must equal the value held in memory after step 8 (old value + 1).
- If the file did not exist before, it must now exist with value `2`.

Failure → *"⚠ Slice counter not incremented — the next /craft:plan call may collide with this slice ID. Inspect `.claude/plans/.next-id` and fix manually."*

### P5 — Durable Capture closed

The planning dialog left no material insight stranded in chat (Procedure step 9 ran).
Verify one of two states holds:

- The `## Decisions Made During This Slice` section contains the decisions/trade-offs that
  surfaced in the dialog (not the `- (none yet)` placeholder), **and** any cross-cutting
  design knowledge produced was written under `.claude/project/design/` with a pointer
  recorded in that section; or
- the dialog genuinely produced nothing of lasting value beyond the three universal
  questions, and that was stated explicitly.

Failure → *"⚠ Durable Capture skipped — material insight from the planning dialog may
exist only in chat and will be lost on the next /clear or compaction. Review the dialog
and write decisions to `## Decisions Made During This Slice` (or cross-cutting knowledge
to `.claude/project/design/`) in `<path>` before continuing."*

### P6 — Epic entry linked

Only when step 5c chose an entry: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/epic-entry-link.sh" resolve "<EPIC_PLAN>"`, run
from the project root, must print a line `SLICE=slice-<NNN> STATE=plan PLAN=.claude/plans/slice-<NNN>-<slug>.md
ENTRY=<ENTRY>`. No entry chosen → passes vacuously.

Failure → *"⚠ Epic entry `<ENTRY>` in `<EPIC_PLAN>` is not linked to slice-<NNN> — `/craft:execute` A6 will reject it."*,
followed by step 8b's guidance for the `ERROR=` reason `link` reported — or, when `link` succeeded, the entry's actual
`resolve` line (and any `IGNORED` line), so the human sees what the epic plan holds now.

### P7 — Demo steps covered

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/demo-steps-state.sh" .claude/plans/slice-<NNN>-<slug>.md` must print `STATE=none` or
`STATE=complete` (step 3b; D44 → *Test data*).

Failure → *"⚠ Demo steps open in `<path>`: <each `REASON=`>. An autopilot's plan gate withholds `[Y]` until they are
covered (`DEMO_OPEN`); a step without its data is a Heavy finding of the visual check."* No `STATE=` line → the same
warning with the helper's `ERROR=`.

---

## Output Format

Success:

```
✓ Plan: .claude/plans/slice-<NNN>-<slug>.md
✓ Pre-assertions: onboarded, template ✓, manifest ✓, counter ✓
✓ Post-assertions: frontmatter ✓, sections ✓, three universal questions answered, counter incremented, durable capture ✓[, epic entry linked], demo steps ✓ | ⚠ <n> open

  [Epic:    epic-<NNN> · entry `<ENTRY>` → slice-<NNN>   (epic plan modified)]
  Trigger: <one line>
  Effect:  <one line>
  Test:    <one line>
  Sub-tasks: <N>

Next: /craft:build
```

Aborted:

```
Plan aborted — <reason>. No changes made.
```

Partial (post-assertion failure):

```
⚠ Plan partially written — <which assertion(s) failed>.
   File: <path>
   Inspect and reconcile manually before running /craft:build.
```

---

## Error Handling

| Situation | Behavior |
|---|---|
| A1 fails (not onboarded) | Abort with `/craft:onboard` recommendation. |
| A2 fails (template missing) | Abort with plugin-reinstall hint. |
| A3 fails (manifest unreadable) | Abort with plugin-reinstall hint. |
| A4 fails (corrupt `.next-id`) | Abort; user inspects manually, no auto-reset. |
| User skips one of the three universal questions | Re-ask; do not write the plan with empty trigger / effect / test sections. P3 would catch a slip, but the dialog should not let it through in the first place. |
| Slug collides with an existing slice file | Append `-2`, `-3`, etc., to the slug. Handled in Procedure pre-step (before step 1). |
| User wants to plan with no clear test strategy | Push back: *"Phase 3 requires a test strategy before Phase 4. If we cannot articulate one, the slice may be too vague — let's break it down further or revisit the goal."* Do not proceed to step 7. |
| P1/P2/P3 fail after write | Warn loudly; emit partial-completion block; do not auto-rollback. |
| P4 fails (counter not incremented) | Warn loudly; user fixes `.next-id` manually before the next /craft:plan. |
| Step 8b `link` fails or P6 fails (epic entry not linked) | Warn loudly; the slice plan stands. Give step 8b's guidance for the helper's `ERROR=` reason; never hand-edit an entry's slice-ID. |
| P7 warns (demo steps open) | Name each `REASON=`; the closing output stays a success and the auto flow runs. The gate of an autopilot run, or the visual check, holds the open steps. |
| P5 fails (Durable Capture skipped) | Warn loudly; the dialog's material insight may live only in chat. Capture it to the Decisions section (or `.claude/project/design/`) before /craft:build. |

---

## Auto Flow (build now or later)

<!-- craft:flow -->
After the closing output of an interactive run, with the slice plan written at `Status: planning`, run the **After
`/craft:plan`** step of `skills/workflow/SKILL.md` (*Auto flow*): ask `${CLAUDE_PLUGIN_ROOT}/scripts/flow-state.sh` (in CRAFT's own source repo: `scripts/flow-state.sh`) for the new plan (no `--from`).
`NEXT=/craft:build` → <!-- craft:choice --> ask one `AskUserQuestion` click (where the tool is not available, the two options as text), **Build now** (starts `/craft:build` at once) / **Later** (several slices can still be
planned ahead — the output's `Next:` line stands); any `STOP=` (`manual` is silent) asks nothing. Only after a
successful closing output, never after a partial write; where the flow applies at all is the rule's (*Where it applies*).

## Subagent Mode (when called by `/craft:execute`)

In an autopilot run's planning stage (`/craft:execute` → Autopilot run → **ap**) a `slice-planner` agent plans one epic
entry with no human present. The brief hands it the epic plan, the entry, the **slice-ID and plan path the master already
allocated**, and — on an `[R]` round — the human's revision note and the plan to revise. The plan file is the
interactive procedure's: <!-- craft:delegates rule=plan-file to=step-7 --> write it exactly as **7. Generate the plan
file** defines it, from the template, with its status and frontmatter — this section only lists what differs.

- **No dialog.** Steps 1–5b are answered, not asked: from the epic plan's `## Vision` and the entry's intent, the design
  records under `.claude/project/design/` the epic names, `intent.md` / `rules.md`, the prior slice archives and the
  codebase. Step 5's sketch is skipped. `Depends-On:` names only slice-IDs that exist (5b's rule) — a sibling entry
  planned in the same round has its ID in the brief.
- **An answer you cannot give is a question, not a guess.** When the trigger, the effect or the test strategy cannot be
  stated from those sources, write the section anyway with one line `NEEDS-HUMAN: <the question, in one sentence>` —
  never an empty section, never an invented answer. `scripts/plan-gate-state.sh` counts these lines, and the plan gate
  withholds `[Y]` until none is left. The same holds for a decision the plan depends on that only the human can take.
- **The verify block is required.** `## Test Strategy` carries a `<!-- craft:verify -->` block (grammar: the header of
  `scripts/verify-run.sh`) with at least one check that exercises the trigger and asserts the effect — it is how an
  autopilot run passes Phase 5 without a human (D35). A slice whose effect no command can check gets a `NEEDS-HUMAN:`
  line saying so.
- **The visual block, for a page** (D44, slice-116). When the project has pages and the entry changes what one shows —
  a view, a template, a style, a component; in doubt it does — `## Test Strategy` also carries a `<!-- craft:visual -->`
  block (grammar: the header of `scripts/visual-measure.sh`) naming the pages the entry changes, with a `server` line
  when they need a server the plan can start. Without it the autopilot's visual check never runs: a3 holds the slice
  when the stack-pack declares the page's path, else the page lands unseen. A page you cannot name — its URL, the command that serves it, the logged-in marker of a login — gets a
  `NEEDS-HUMAN:` line saying so, never a guessed URL. When the project's seed holds a local test account word for word, the login
  is `- login :: form …` with it — it needs no human and never expires; login and pages name the same host. A project without pages (a CLI, a library, a backend) gets no
  block: its checks by command stand alone.
  Step 3a's `ui-paths-state.sh pack` answers what counts as a page's file, the asset build and the seed location. A planned
  change under a `UI=` path that nobody can see gets the line `- no visible change :: <reason>` instead of the block: the
  gate shows it, and only the human's `[Y]` releases it. The layout test is a decision line, never a sub-task.
- **The demo block, with the visual block** (D44 → *Test data*, slice-118). Step 3b's `<!-- craft:demo -->` block, from
  the sources: data the project's seed or fixtures hold is named; data that does not exist is
  `missing: <business case> — generate? which variations?`, never invented — `plan-gate-state.sh` counts it as
  `DEMO_OPEN`, and the gate withholds its approval. The human's `[R]` note that answers it turns the step into
  `seed: <business case> → <file>` with the sub-task `Seed: <business case> → <file>`, business-coherent.
- **The pipeline marker.** Add the frontmatter line `> Planned-by: autopilot` directly below `> Depends-On:`. It is what
  makes the plan await the gate (`scripts/plan-gate-state.sh`); a hand-planned slice never carries it.
- **Steps 6, 8 and 8b are the master's.** Use the ID and path from the brief; never read or write `.claude/plans/.next-id`
  and never run `epic-entry-link.sh link` — parallel planners would race on both.
- **Step 9 and the post-assertions** run as written, except P4 and P6 (the master's). P5's decisions include every
  judgment call the plan rests on that the sources did not settle, so the human sees them at the gate. P7's open
  `missing:` steps are expected here: the gate asks them.
- **An `[R]` round** rewrites the named plan in place, same ID and path, taking the note as the human's answer — a
  `NEEDS-HUMAN:` line the note answers is replaced by the answer. Record the revision as a decision line. An entry whose
  first planning failed has no plan file yet: plan it fresh at the given ID and path, the note as context.
  **A note from the `plan-architect`** (an autonomous revision round, slice-055; one plan may get several) names its
  finding ID: apply it, or —
  when applying it would break the plan's own entry or a source the plan rests on — leave the plan as it is and record
  why as a decision line naming that ID. The architect's next round judges the result; never skip a note silently.
  An architect's note is never the human's answer: it never replaces or removes a `NEEDS-HUMAN:` line — a question the
  note touches stays for the gate — nor turns a `missing:` demo step into `seed:`: whether data is generated, and which
  variations, is the human's answer at the gate.
- **Write `NEEDS-HUMAN:` plainly** — at the start of its own line, or as a list item; `scripts/plan-gate-state.sh` also
  reads a checkbox, a number or bold around the marker, never a mention mid-sentence.

Return one line — `PLANNED slice-<NNN> <path> NEEDS_HUMAN=<n>`, or `FAILED slice-<NNN> <reason>` when no plan file
could be written — and nothing else the master would have to read.

---

## What This Command Does NOT Do

- It does **not** write any code.
- It does **not** start Phase 4. Update the slice plan's `Status:` to `implementing` only when `/craft:build` actually starts — not here.
- It does **not** commit anything.
- It does **not** modify `intent.md` or `rules.md`. Architectural insights surfaced during planning go into the plan's `## Decisions Made During This Slice` section (Durable Capture, Procedure step 9) — or, when cross-cutting, into `.claude/project/design/` — and are promoted (or not) in Phase 9.
- It does **not** auto-rollback on post-assertion failure. Partial state is surfaced for human reconciliation.
