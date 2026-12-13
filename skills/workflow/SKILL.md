---
name: workflow
description: The 9-phase coding loop — the methodological backbone of this plugin. Loaded by every phase command. Defines phase semantics, transition rules, knowledge model, autonomy taxonomy, and the rule-conflict policy. Use whenever a slash command needs to know "what phase am I in and what is allowed here?".
---

# Workflow — The 9-Phase Coding Loop

This skill is the operational specification of the plugin's universal coding workflow. Every phase command (`/craft:brainstorm`, `/craft:grill-me`, `/craft:plan`, `/craft:build`, `/craft:test`, `/craft:recap`, `/craft:refactor`, `/craft:review`, `/craft:commit`) reads this skill to know what it owes the user and what it is allowed to do.

The workflow is **language- and stack-independent**. The same nine phases apply whether you are writing a shell script, a Python library, a Rust CLI, a Laravel monolith, or a Terraform module.

This file is the core every phase needs; the phase details, the marker contract, the autonomy details and the
worktree / handoff rules are read on demand, one section at a time, from `references/workflow.md` (`## Sections`).

---

## Core Principle

> **Universality with constant control.** Same workflow, same control surface, regardless of stack.

Two failure modes the loop is designed to prevent:

1. **The unstructured-agent failure**: agent runs free, refactors things that worked, drifts into the context-window dumb zone, loses product direction after ~5 iterations.
2. **The waterfall-with-AI failure**: agent over-plans a feature it doesn't understand yet; the product-feel only emerges through iterations the plan can't predict.

The 9-phase loop solves both by keeping each iteration short, end-to-end testable, and disciplined about what knowledge persists between iterations.

---

## The Nine Phases

| # | Phase | Default Autonomy | Owns | Produces |
|---|---|---|---|---|
| 1 | **Brainstorm** | Level 0 | Idea exploration before code | A short Markdown checkpoint of explored ideas |
| 2 | **Alignment** | Level 0 | Shared understanding (human ↔ agent, or human ↔ team) | A short Markdown checkpoint of decisions and constraints |
| 3 | **Planning** | Level 1 | Vertical-slice plan with test strategy | `.claude/plans/slice-NNN-<slug>.md` |
| 4 | **Implementation** | Level 2 | Code that satisfies the slice | Code changes, green automated tests |
| 5 | **Testing & UX feedback** | Level 1 | Human hands-on verification | Confirmation or bug/UX-issue feedback |
| 6 | **Recap** | Level 1 | Explanation of what was built and why | Slice archive entry draft |
| 7 | **Refactoring** | Level 1 | Small structural improvements | Cleaner code, same green tests |
| 8 | **Review** | Level 1 | Independent fresh-eyes review of the slice artifact | Severity-graded findings, bounded in-phase fixes, a Commit gate |
| 9 | **Commit & Cleanup** | Level 1 | Atomic commits + slice archive promotion + plan closing | Commits, slice archive entry, closed plan file (deleted, or moved into `.claude/plans/.closed/`) |

After Phase 9, the loop returns to Phase 3 for the next slice. Phases 1 and 2 are typically only run at project start or when entering a major new domain — not every slice.

---

## Knowledge Model

Three layers, distinct sources of truth, distinct discipline.

| Layer | Content | Ground truth | Persisted in |
|---|---|---|---|
| **State** | What exists today | Code, git, configs | Not duplicated; read on demand |
| **Intent** | What we want & why | Human-authored | `.claude/project/intent.md` (≤80 lines) |
| **Rules** | Operational distillation | Derived from State + Intent, **materialized** | `.claude/project/rules.md` (≤80 lines) |

Plus supporting files:

- `.claude/project/roadmap.md` — long-term phases / releases (optional)
- `.claude/project/design/*.md` — cross-cutting design knowledge (domain model, scenario
  catalog, matrices); on-demand reference, **not** loaded on `/craft:prime` (see
  `durable-capture` in `## Sections`)
- `.claude/project/slices/slice-NNN-<slug>.md` — archived completed slices (Decision Log)
- `.claude/plans/slice-NNN-<slug>.md` — currently active slice plans (ephemeral)

---

## When Phases 1 and 2 Run

Phases 1 and 2 are **not run every slice**. They are appropriate when:

- A project is brand new (Phase 1 = product brainstorm; Phase 2 = alignment with the human).
- A major new domain opens inside an existing project (e.g., adding a recommendation engine to an e-commerce site).
- A slice plan in Phase 3 reveals fundamental disagreement that planning cannot resolve — kick back to Alignment.

For routine feature slices, the loop starts at Phase 3 and runs through Phase 9.

---

## How Phase Commands Use This Skill

Every `/`-command that drives a phase reads this SKILL.md, and the sections of `## Sections` it needs, to know:

- Its phase-default autonomy level.
- The structured outputs it owes (e.g., `/craft:plan` must answer the three universal questions).
- The transition criterion to the next phase.
- The token-brake / bundle rules for its session window.

Commands that span phases (`/craft:debug`, `/craft:handoff`, `/craft:pause`, `/craft:abort`, `/craft:intent-update`, `/craft:status`) use this skill for the knowledge model and autonomy taxonomy, not the phase semantics.

`/craft:onboard` references this skill when generating the initial `rules.md` to inform the user about workflow conventions that apply to their project.

---

## Sections

This file is the core every phase needs. The rest of the workflow's rules live in `references/workflow.md`, one anchored
section each, in the order below. Read a section whole, right before you apply it — one section per call: two in one
output pass context-mode's ~4 KB cut and arrive cut off.

```
bash "<plugin-root>/scripts/reference-section.sh" "<plugin-root>/references/workflow.md" <anchor>
```

`<plugin-root>` is the resolved plugin root the phase command hands over — the directory two levels above this file
(`<plugin-root>/skills/workflow/SKILL.md`); a skill read as a file is not substituted. In CRAFT's own repo it is the
project root. `ERROR=` → `grep -n 'craft:anchor <anchor>'` in that file, then `Read` offset / limit through the
section's heading to the next heading or anchor.

**A pointer resolves here.** A pointer `skills/workflow/SKILL.md → <title>` (or `*<title>*`) names a title of this list —
the section's own title, or a part it holds (listed after it): read that anchor, and a `(continued)` anchor below it too
when the part you need is there. *Auto flow* → *The pause request* is the `pause-request` anchor.

The phases:

- `phase-1` — Phase 1 — Brainstorm
- `phase-2` — Phase 2 — Alignment
- `phase-3` — Phase 3 — Planning (Vertical Slicing): the three universal questions, slice properties, granularity, output
- `phase-4` — Phase 4 — Implementation
- `phase-5` — Phase 5 — Testing & UX Feedback: sub-steps, UX issue handling, bug discovery, Phase 5 cannot be skipped
- `phase-6` — Phase 6 — Recap
- `phase-7` — Phase 7 — Refactoring
- `phase-7-dropped` — The Phase-7-dropped rule
- `phase-8` — Phase 8 — Review: purpose, fresh-agent invocation, the findings rubric
- `phase-8-continued` — Phase 8 (continued): soft volume cap, escalation, findings record, round cap, ad-hoc mode, output
- `phase-9` — Phase 9 — Commit & Cleanup: sub-steps, commit convention

The status graph:

- `phase-transitions` — Phase Transition Rules
- `marker-contract` — The marker contract: `craft:writes` / `craft:reads`, its rules, `craft:delegates`
- `marker-contract-table` — The marker contract (continued): both ways, and the transition table (`craft:transitions`)
- `transition-notes` — The transition table: four notes, and what is not in this graph

Knowledge and autonomy:

- `durable-capture` — Durable Capture: where lasting insight goes, rules discipline, update discipline
- `autonomy` — Autonomy Taxonomy: the levels, action-type force-overrides, bundling
- `choice-prompts` — Choice prompts (the lettered-choice-prompt convention): where the legend lives, a click
- `choice-prompts-continued` — Choice prompts (continued): dependent questions, content in the question text, vague
  answers, the cache-guard stops, no human (the rendered legend)
- `auto-flow` — Auto flow (the Slice Flow rule, D42): where it applies, the `--from` value, the helper call
- `auto-flow-verdict` — Auto flow (continued): `NEXT=` / `STOP=`, human decisions stay human, the end, after
  `/craft:plan`, manual
- `pause-request` — The pause request: the words, the finding (re-test T3), rule 1 (record it)
- `pause-request-rules` — The pause request (continued): rules 2–4 (check, the pause action, settle)

Policies and gates:

- `rule-conflict` — Rule-Conflict Resolution: the three-stage rule override
- `self-verification` — Self-Verification (Bugs)
- `pre-post-assertions` — Pre/Post-Assertions (Durable-State Commands): required and exempt commands, structural
  shape, failure semantics
- `tool-dependencies` — Tool Dependencies
- `priming-gate` — Session Priming Gate: the session marker, command classification
- `priming-gate-procedure` — The ensure-primed gate (sub-procedure); under `/craft:execute` (worktree execution)
- `cross-slice-memory` — Cross-Slice Memory
- `mid-phase-abort` — Mid-Phase Abort
- `pause-record` — Pause record — `Paused-status` and `Paused-since`

Worktree execution and handoffs:

- `worktree-mode` — Worktree Execution Mode
- `subagent-contract` — Subagent-callable contract
- `handoff-marker-format` — Handoff marker format
- `handoff-lifecycle` — Handoff marker lifecycle — live, stale, resolved: the pairing table, episodes
- `handoff-lifecycle-readers` — Handoff marker lifecycle (continued): one decision, the readers, resolving
