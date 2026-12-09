# Slice 096 — prime-md-lean

> Completed: 2026-12-09
> Commits: 2c74ea7..e8d0aaa (on main, no PR) · epic-007 entry `prime-md-lean` · epic archive: epic-007-lean-prime.md (once the epic closes)

## What

`/craft:prime` is lean: `commands/prime.md` is about 4.2 KB instead of 54.8 KB. It runs `scripts/prime-report.sh`, relays
the block and fills the three lines only the agent can write (project, drift check, baseline). Only for an `ACTION=` line
— an offer, the abort, the cleanup hint — does it read one section of the new `references/prime.md`; in the common
all-green case it does not read that file at all.

## Why

Every session start loaded about 55 KB of rule prose into the context, although the script already runs those rules as
code. `references/prime.md` takes the sections over verbatim and under their old step numbers, so every "prime step 4f /
4h" reference stays true and the harnesses only follow the new path. What the script deliberately does differently from
the old prose is stated there as its rules.

### Walk-through

The SessionStart hook nudges `/craft:prime`. The agent probes context-mode, checks the onboarding, runs the script once,
loads intent, rules and the baseline, and prints the block with the slots filled; the `✓ Language:` line's `chat=` is the
session's language. For each `ACTION=` line an awk one-liner pulls the section under the matching `<!-- craft:anchor -->`
marker; the offer runs only on a yes. Then it writes `.primed`. `test-prime-report.sh` pins the 4,500-byte ceiling, the
script call, every `SLOT=`, the anchors in both directions and runs prime.md's own awk line per anchor (a heading first,
under context-mode's ~4 KB output cut), with 8 mutations; eight harnesses and `onboard.md` point to the new file, and the
plugin cache drift check counts `references/`. A headless probe (sonnet, a copy of picknGoLite) printed the same block as
the script; the human test ran in a copy of easyBeleg.

## Decisions

- **Section headings in `references/prime.md` keep their step numbers** — `### 4h. Statusline tap` under the anchor
  `statusline-tap`; CLAUDE.md, the helpers, the hook, the script's own lines and the docs site say "prime step 4f / 4h /
  5c", and every such reference stays true. *Why not* renumber: dozens of edits outside the slice for no reader's gain.
- **prime.md ceiling 4,500 bytes, pinned by the harness** (user) — room above 4 KB for the abort and the slots, without
  letting prime.md grow back unnoticed.
- **Phase 5 includes the human test in easyBeleg** (user) — the saving is interactive-only behaviour; it ran in a clone
  (a coding session was running in the original), `--plugin-dir` on the working tree.
- **No prose change to carry into the script** — since `a01ad59` prime.md changed only by slice-098's content marker on
  two offer lines; the script prints no question text.
- **`references/prime.md` keeps the reference sections verbatim** — Step 1 (tool health), 4b, 4d, 4e–4h, 5c, the Output
  Format and the Error Handling table, each under its old heading; the harness pins follow by path. Dropped, because the
  script does them or prime.md says them: Purpose, Steps 2–3, 1–4, 4c, 5, 5b, 6–9 — with step 7 goes prime.md's prose copy
  of the 7-day stale default (one of the copies slice-095's R1-5 counted).
- **An anchor is a `<!-- craft:anchor <a> -->` line directly above the section's heading** — prime.md reads one section
  with an awk line; the harness checks each anchor once, against the script's ACTION anchors in both directions, and runs
  that awk line so every section (the abort's exempt) stays under 3,900 characters.
- **A plugin-root placeholder in a section read with awk is not filled in** — prime.md names `${CLAUDE_PLUGIN_ROOT}` and
  `DATA`'s helper path, as onboard's borrow note already did.
- **references/prime.md is a declared-zero site of test-model-enum** — it holds step 4b, so it is a declaration reader
  (its own unreachable fallback) and listed with 0 markers; commands/prime.md stays listed at 0 too.
- **Headless probe: block equal** — every non-slot line byte-equal to `prime-report.sh`'s block, the slots in place, both
  offers handled from their sections (asked as text in `-p`), `.primed` written.
- **Phase 5: [W]** (user) — the `/context` messages value was not reported back.
- **The reference sections stay verbatim — this supersedes slice-094's "temporary double"** (review R1-9) —
  `scripts/prime-report.sh` is the one implementation, references/prime.md the text a human reads and the pins guard.

## Commits

- `2c74ea7` — fix(scripts): count references/ in the plugin cache drift check
- `13c121c` — feat(commands): run /craft:prime from prime-report.sh, its rules in references/prime.md
- `e8d0aaa` — docs: describe the lean /craft:prime

## Follow-ups

- R1-9 Light · Rethink · slice-094's "temporary double" is now permanent without a recorded decision; references/prime.md
  and model-defaults.md both read as the one definition — recorded as a decision above; whether the reference sections
  shrink to their offer-only parts stays open.
- slice-095's R1-5 (status.md's Phase-label table names no bound copy; the 7-day default's remaining copies) — prime.md's
  copy is gone; the one declaration is still undecided.
- `/craft:onboard` reads `references/prime.md` → Pre-flight Step 1 with `Read`: the whole 44 KB file is over
  context-mode's cut, as the 55 KB prime.md was before — an anchor read there would fix it.

## How (Diagram)

```mermaid
flowchart LR
  H[SessionStart hook] --> P[commands/prime.md ~4.2 KB]
  P --> S[prime-report.sh]
  S --> B[status block + slices]
  S --> SL[SLOT= project / drift / baseline]
  S --> A[ACTION= … ANCHOR=]
  A --> R[one section of references/prime.md]
  R --> O[offer, Level 1 — runs on a yes]
  B --> M[.primed]
  T[test-prime-report.sh] -.ceiling · SLOT · anchors both ways · section size.-> P
```
