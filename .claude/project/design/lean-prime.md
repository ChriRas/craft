# Lean `/craft:prime` — load on demand

> Design record for epic-007 (lean-prime). Source: a handover from an easyBeleg session on
> 2026-12-09 (`/context` right after `/craft:prime`), measured against CRAFT v2.2.0 (installed copy),
> plus the epic-shaping dialog of 2026-12-09. Cross-cutting: the same pattern is the candidate for
> the other large commands (see *Follow-up*).

## Finding

`/context` after prime in easyBeleg: 97k of 400k used, **messages 49.7k** — the largest single item
the command text itself.

- `commands/prime.md` = **54,810 bytes ≈ 14k tokens**, injected in full at every session start.
- Prime also loads `skills/senior-developer/SKILL.md` (≈ 5 KB) and reads intent / rules / roadmap in
  full (easyBeleg ≈ 29 KB ≈ 8k tokens). context-mode's Read hook caps those reads anyway (a file over
  its one-read limit is refused or cut), so the agent fetches the sections piecemeal — detours that
  cost context too. Reproduced in the CRAFT repo on 2026-12-09: rules.md (20.5 KB) and roadmap.md
  (41 KB) were refused, intent.md and the baseline cut.
- The agent calls ~10 helpers one by one and maps their output keys to status lines itself — those
  mapping rules are most of prime.md.

Section sizes (bytes, CRAFT repo working tree 2026-12-09, `### ` level):

| Section | Bytes | Needed in the common case? |
|---|---|---|
| 4b Agent model resolution | 9,121 | only with overrides set |
| 4d CRAFT profile (+ autopilot budget, slice flow) | 6,354 | only on ⚠ / WARN |
| Error Handling (table) | 5,260 | only on an error |
| 4h Statusline tap | 4,434 | only when not `wired` |
| Pre-flight Step 1 Tool health | 4,374 | only when something is missing |
| Output Format | 3,493 | yes (compact) |
| 4f Local-state gitignore | 2,960 | only on `absent` |
| 5c Plugin runtime drift | 2,405 | only in the CRAFT repo |
| 4e Read-only context | 2,094 | only when declared |
| 8 Recommended next action | 2,006 | yes |
| 4g Delete-safe | 1,516 | the line yes, the details no |
| Rest (Purpose, 1–3, 4, 4c, 5, 5b, 6, 7, 9, NOT-Do) | ≈ 7,000 | partly |

## Target shape

1. **One script prints the status block.** `scripts/prime-report.sh --project <root>` calls the
   existing helpers and prints the **finished** block plus machine-readable `ACTION=` lines for
   everything that needs a question or an abort (e.g. `ACTION=offer-gitignore-apply`,
   `ACTION=offer-statusline-apply`, `ACTION=abort-missing-tools`). The mapping rules move from the
   prompt into code — testable, deterministic.
2. **`commands/prime.md` shrinks to ≈ 3–4 KB:** run the script, show the block unchanged, for each
   `ACTION=` line read its section in the reference file and follow it, write the marker.
3. **`references/prime.md`** holds today's detail sections (4b/4d/4e/4f/4g/4h/5c) and the error
   table, with stable anchors the `ACTION=` lines name — read only on demand.
4. **Project knowledge as an index:** prime shows one-liners (project, stack, active goals) and the
   headings of intent / rules / roadmap with line numbers; the phases read the sections they need.
   `## Tabus (Anti-Patterns)` and `## Code Conventions` of rules.md are always loaded in full.

Expected saving per session start: ≈ 12k tokens from prime.md, plus part of the project knowledge.

## Constraints

- The status block's behaviour and output format stay the same — the user reads it every day.
- Questions that write (4e / 4f / 4h `--apply`) stay Level 1: the script proposes, never writes.
- The "no copy of the values in prime.md" rule stays: `model-defaults.md`, `usage-state.sh` and
  `flow-state.sh` remain the single sources; the script reads them, it carries no copy either.
- The Rules ↔ State drift check (step 3) is the agent's judgment against free-form rules — it stays
  in the prompt, compact, and is not scripted.

- context-mode's hooks cut any single tool output above about 4 KB (measured 2026-12-09: a 4,234-byte Bash
  output and the 4,960-byte baseline Read were cut, 3,900 bytes were not). Whatever prime must see in full —
  the report block, the knowledge index with Tabus / Code Conventions — stays below it, or names line ranges
  to read in pieces (slice-097).

## Acceptance (epic level)

- `wc -c commands/prime.md` ≤ ~4 KB.
- The block `prime-report.sh` prints in easyBeleg matches today's block (versions aside).
- Tests for `prime-report.sh` cover every status-line variant (✓ / · / ⚠ / abort).
- `/context` right after prime in easyBeleg: messages clearly below 49.7k.

## Follow-up (not in epic-007)

The same pattern fits the other large prompts: `commands/execute.md` 119 KB, `commands/commit.md`
85 KB, `skills/workflow/SKILL.md` 72 KB, `commands/onboard.md` 43 KB, `commands/review.md` 37 KB
(sizes from the handover, v2.2.0). Its own epic.
