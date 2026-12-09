# Slice 097 — knowledge-index

> Completed: 2026-12-09
> Commits: de69e7f..1fadb58 (on main, no PR) · epic-007 entry `knowledge-index` · epic archive: epic-007-lean-prime.md (once the epic closes)

## What

At session start `/craft:prime` no longer loads the project knowledge whole — intent.md, rules.md, roadmap.md and
CLAUDE.md, about 113 KB here — but an index of about 2.5 KB: every `##` heading with its line number, rules.md's Tabus in
full and, when it does not fit, Code Conventions by its line range. Every other section is read by its range when a phase
needs it; `/craft:plan` does the same.

## Why

context-mode cuts any one tool output above about 4 KB, so a full read either filled the window or arrived as a fragment —
at worst without the tabus, the one part that must always be loaded. The index stays under 3,900 bytes and fits what it
prints by priority, Tabus first; what does not fit is named by its range with a `⚠`. CLAUDE.md is no longer read: Claude
Code loads it into every session itself. The cases live in test-prime-report.sh, no new harness — the index is part of
prime's session start.

### Walk-through

prime runs prime-report.sh as before and loads the baseline and the index in parallel. `scripts/knowledge-index.sh` reads
each knowledge file through example-regions.sh (a heading in an example block is none; an unclosed fence is named),
prints `KNOWLEDGE=` and `HEADING=` lines and the two sections while the budget holds. For the slot lines prime reads only
`## Stack & Tools` and the title, in pieces; without the helper, references/prime.md's Error Handling finds the sections
by `grep -n '^## '`. plan.md holds the index and reads the Architectural Decisions or Non-Goals on demand; A1 judges the
onboarding by the index.

## Decisions

- **The output stays under the context-mode cut** (user) — context-mode's hooks cut any one tool output above about 4 KB
  (a 4,234-byte Bash output and the 4,960-byte baseline Read were cut, 3,900 bytes were not). Over budget the helper names
  line ranges plus a `⚠`, and prime reads them in pieces. *Why not* always print the sections: a cut output silently
  loses the tabus.
- **prime stops reading CLAUDE.md** (user) — Claude Code puts the project's CLAUDE.md into every session's context
  itself; prime's read doubled it (this repo: 39.7 KB).
- **Only `##` headings are indexed** — intent / rules / roadmap carry 5 / 8 / 2 `##` headings here; a section is read by
  its line range.
- **Cases go into `test-prime-report.sh`, no new harness** — the helper is part of prime's session start.
- **`/craft:plan` uses the index too** (user) — its Pre-flight step 1 read intent.md and rules.md in full, the same cut.
- **Sections are fitted one by one, Tabus first** (Phase 4, deviating from the plan's both-or-neither) — here the Tabus
  (1.1 KB) come in full and only Code Conventions (2.3 KB) is a range.
- **Exit codes: 0 ok, 1 `ERROR=`, 2 usage** — a missing intent.md / rules.md is no prime abort (prime's Pre-flight caught
  it); references/prime.md's Error Handling names the fallback.
- **No Active Goals line at prime** (review R1-7, confirmed by the user in Phase 9) — the design record's target shape
  names "(project, stack, active goals)"; the goals are a `HEADING=` line, read by their range on demand. prime.md has no
  byte room for a goals line (4,496 of 4,500).
- **The budget holds for the whole output, by priority** (review R1-1) — KNOWLEDGE lines, every section's range and every
  ⚠ line always; then the Tabus in full, the headings in file order, Code Conventions in full, each while it fits;
  headings left out are counted in one ⚠ line.
- **Phase 5: [W]** (user) — on the helper's run against this repo and the harness; how an agent follows the new prime.md /
  plan.md is unshown (no headless probe).
- Promoted to `rules.md` (`[R]`): the harness text under `## Stack & Tools` names the index.

## Commits

- `de69e7f` — feat(scripts): add knowledge-index.sh — the project knowledge as an index
- `f134506` — feat(commands): load the knowledge index in /craft:prime and /craft:plan
- `1fadb58` — docs: describe the knowledge index

## Follow-ups

- R1-9 Light · Rethink · epic.md, continue.md, release.md, worktree-clean.md, execute.md, the slice-builder /
  slice-planner agents and skills/craft still read intent.md / rules.md whole, and not all are on the epic's follow-up
  list.

## How (Diagram)

```mermaid
flowchart LR
  P[/craft:prime step 2/] --> K[knowledge-index.sh]
  L[/craft:plan Pre-flight/] --> K
  K --> E[example-regions.sh — blank examples, name an unclosed fence]
  E --> H[KNOWLEDGE= + HEADING= lines]
  K --> S{fits 3,900 B? by priority}
  S -->|Tabus, headings, Code Conventions| F[SECTION= … END_SECTION=]
  S -->|no| R[SECTION_RANGE= / ⚠ — read in pieces]
  H --> X[a phase reads a section by its range]
```
