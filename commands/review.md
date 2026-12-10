---
description: Phase 8 — independent fresh-eyes code review of the slice. A subagent with a clean context window classifies findings on the severity × fix-nature rubric; bounded local edits are fixed in-phase, the rest escalate, and Commit is gated until heavy needs-rethinking findings are resolved.
allowed-tools: ["Bash", "Read", "Write", "Edit", "Glob", "Grep", "Task"]
---

# /craft:review — Phase 8 Code Review

## Purpose

An independent, fresh-eyes review of the artifact that will actually be committed. Review runs *after* Refactor so it sees the real shipped delta. A subagent with a clean context window does the reviewing — four-eyes independence comes from the fresh window, not from blinding the reviewer.

Phase 8 both **finds and fixes**: bounded local edits are resolved here, anything that needs rethinking escalates, and Commit (Phase 9) is gated until every heavy needs-rethinking finding is resolved.

Follow `skills/workflow/SKILL.md` Phase 8 mechanics — in particular the findings rubric, the soft fix cap, and the autonomy profile.

---

## Pre-flight

> **Ensure-primed gate** — before the checks below, if the session marker `.claude/plans/.primed` is absent, emit *"Session not primed — running /craft:prime first"*, run `/craft:prime` (it loads project context, verifies the required tools, and writes the marker), then resume this command. Silent no-op when the marker is already present. Defined in `skills/workflow/SKILL.md` → **Session Priming Gate**.

### 1. Locate the active slice

- `Glob` `.claude/plans/*.md`.
- If multiple slices → ask the user which one to review. <!-- craft:choice --> Ask it with `AskUserQuestion` (one option per slice); where the tool is not available, a numbered list as text.
- If none → stop with `No active slice to review. Run /craft:recap first (Phase 6 is what hands a slice to Review — via /craft:refactor only in a project that keeps Phase 7), or /craft:plan to start one.`

### 2. Determine the mode

`/craft:review` runs in one of two modes, decided by the slice's `Status:`:

- **Phase-8 mode** — <!-- craft:reads status=reviewing --> `Status:` is `refactoring`, `reviewing`, or `committing` (the slice has reached the review phase). Full review: classify, fix bounded local edits in-phase, escalate the rest, gate Commit. <!-- craft:writes status=reviewing --> Update `Status: reviewing` if not already.
- **Advisory mode** — `Status:` is any earlier value (`planning`, `implementing`, `testing`, `review`). This is an ad-hoc mid-flow review — the large-slice escape hatch. It **produces findings only**: it fixes nothing, writes no in-phase edits, and changes no `Status:`. Tell the user: `Ad-hoc advisory review — findings only, no fixes, no phase change.`

### 3. Load the declared stack-pack

Review is code-near work, so it loads the project's stack-pack the same way `/craft:build` and `/craft:refactor` do. `Read` the `## Personality` section of `.claude/project/rules.md`:

- If it declares a `Stack-Pack:` other than `none`, resolve the pack — `skills/<name>/SKILL.md` (plugin-shipped) or `~/.claude/craft-personalities/<name>/SKILL.md` (user-added). If found, `Read` it (and its `references/` files as the work needs) and emit `✓ Stack-pack loaded: <name>`.
- If a pack is declared but the file cannot be found, emit `⚠ Stack-pack <name> declared but not found — reviewing on the Senior-Developer baseline only` and continue.
- If no pack is declared (`none`, or no `## Personality` section), proceed on the Senior-Developer baseline alone — no stack-pack line.

### 4. Round cap (Phase-8 mode only)

A slice gets a limited number of Phase-8 review rounds (slice-052). The limit and every count here are the helper's —
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/review-findings-state.sh" <slice plan>` prints `PHASE8_ROUNDS=` and `ROUND_CAP=`;
the base value is defined there only, and each `- note · extra round granted: <why>` line in the record raises it by
one. Run it now (a helper that cannot run is never clear — `step-6-record`'s rule) and decide:

- `PHASE8_ROUNDS` + 1 below `ROUND_CAP` → an ordinary round.
- `PHASE8_ROUNDS` + 1 equal to `ROUND_CAP` → this is the **final round**: no later round will look at what it leaves
  open, so Steps 4, 5 and 7 route through Step 7's **cap route** — nothing loops back without a granted extra round.
- `PHASE8_ROUNDS` at or above `ROUND_CAP` → **no new round.** Skip Steps 1–6 — nothing is reviewed and no round is
  written — and go to Step 7, whose cap route resolves the open lines. Tell the user:
  `Round cap (<ROUND_CAP>) reached — no further review round; resolving the open lines.`

---

## Sections

The procedure (Autonomy Level 1) lives in `references/review.md`, one anchored section per step. Read each whole,
right before you run it, and follow it:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/reference-section.sh" "${CLAUDE_PLUGIN_ROOT}/references/review.md" <anchor>
```

In CRAFT's own repo, with the plugin root unresolved, `<project-root>/` for both. A plugin-root placeholder inside a
section is not filled in: use `${CLAUDE_PLUGIN_ROOT}`. `ERROR=` → `grep -n 'craft:anchor <anchor>'` in that file, then
`Read` offset / limit through the section's heading to the next heading or anchor.

In order, Phase-8 and advisory mode alike — each section says where a mode differs:

- `error-handling` — first: the situations that change a step
- `findings-rubric` — the two classification axes; the brief carries it
- `step-1-brief` — assemble the review brief
- `step-2-reviewer` — run the `code-reviewer` subagent (fresh context)
- `step-3-present` — present the findings
- `step-4-fixes` — apply in-phase fixes under the soft fix cap
- `step-5-escalations` — handle escalations
- `step-6-record` — write the findings record
- `step-6-resolution` — the resolution field and reopens
- `step-7-gate` — the gate: resolve the open lines
- `step-7-decide` — the cap route, then clear, blocked or loop back
- `step-8-loop-back` — only when Step 7 routes a loop-back
- `step-9-breaker` — only in an autopilot run
- `output-format` — the closing output
- `subagent-mode` — under `/craft:execute`'s slice-builder: read it before all others; it says what changes

No new round (Pre-flight step 4): skip Steps 1–6, start at `step-7-gate` and read on in order from there.

---

## Auto Flow (the interactive end)

<!-- craft:flow -->
At the end of an interactive run, after the closing output (`output-format`), run the **Auto flow** step of `skills/workflow/SKILL.md`
(*Auto flow* — where it applies, the `--from` value of this command, how to act on the verdict): ask
`${CLAUDE_PLUGIN_ROOT}/scripts/flow-state.sh` (in CRAFT's own source repo: `scripts/flow-state.sh`) and act on its
`NEXT=` / `STOP=` only.

<!-- craft:pause-word --> **A message that is only a pause word** (*The pause request*, `skills/workflow/SKILL.md`) that reaches you while this command runs — in auto and manual flow alike, whether or not the hook fired — makes you do four things in this order: run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/pause-request.sh" request --project "<project-root>"` first (in CRAFT's own source repo: `scripts/pause-request.sh`), finish the running step, run `/craft:handoff`, then `/craft:pause`.

## What This Command Does NOT Do

- It does **not** commit. Phase 9 / `/craft:commit` does that.
- It does **not** fix needs-rethinking findings — those escalate by design, even when the edit looks tiny.
- It does **not** close a slice while a Heavy + needs-rethinking finding is open.
- It does **not** loop a slice back to Phase 4 on its own judgment — Step 8 runs only on the user's route choice, or on the autopilot breaker's deterministic rule (`TRIP=none`, one loop-back per finding).
- It does **not** promote decisions to `intent.md` / `rules.md`. That dialog is Phase 9.
- In advisory mode it does **not** change `Status:` or apply any edit.
