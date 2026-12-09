# Slice 098 — choice-content

> Completed: 2026-12-09
> Commits: 528b422..ce08dff (on main, no PR) · stand-alone slice

## What

At the 29 CRAFT sites where the human judges content — a recap paragraph, a commit split, a decision, a review finding,
a diff — that content now stands in the `AskUserQuestion` question itself, above the clickable options. Before, it stood
only in the text printed above the dialog, which the open dialog hides.

## Why

The human wants both: see the content and still click. A rule that lives only in `skills/workflow/SKILL.md` is read by no
session (human test T2), so each such site carries `<!-- craft:choice content -->` and the phrase `the content in the
question text` in its marked sentence, and `scripts/test-choice-prompts.sh` binds both to a declared count per file — the
pattern of slice-077's `sequence` marker. Bare picks (which slice, a yes / no that is its own content) and the W/B/U after
the human's own test stay plain.

### Walk-through

A command reaches a marked site — e.g. `/craft:intent-update`'s apply / revise / cancel. The site sentence tells the agent
the content goes into the question text, so it puts the diff into the question and the three options below it. The
harness reads every marker through `example-regions.sh`, counts choice / typed / none / sequence / content per file,
compares them with the declarations in both directions, checks the phrase on every content line and pins the rule in
SKILL.md; four new mutations go red (phrase removed, marker turned plain, count changed, rule removed). The human test
(`/craft:intent-update` in picknGoLite, a `--plugin-dir` session) showed the diff inside the dialog.

## Decisions

- **The content goes into the question text, the options stay clickable** (user) — an open `AskUserQuestion` dialog
  hides the text printed before it: the slice-095 recap asked "is this right?" about paragraphs the human could not see,
  and a typed answer line instead was not wanted either. This should always work in CRAFT.
- **Bound at each site, like slice-077's `sequence` marker** (user, option B; also in `rules.md` → Workflow Rules) — a
  rule only in `skills/workflow/SKILL.md` is never read (human test T2), so each content-judging site carries
  `<!-- craft:choice content -->` and the phrase on its line, and `scripts/test-choice-prompts.sh` binds both.
- **The 29 content sites** — a site is marked where the human judges content the agent produced (a text, a proposal, a
  list, a diff, a finding, incoming commits), not a bare pick: block.md (the assembled block), continue.md (the Pause
  Note), execute.md (the exact settings change), intent-update.md (the diff), onboard.md (classification, a skill
  collision's two versions, the apply plan, each triaged note, a candidate), recap.md (each paragraph), prime.md (the
  gitignore and statusline changes), commit.md (split, messages, each decision, the `[I]` / `[R]` diff, record
  messages), release.md (the uncommitted changes), unblock.md (the change), review.md (the batch, each finding, an
  earlier line with its verdict, a cap-route line, each finding to classify), plan.md (the sub-task list), upgrade.md
  (the incoming commits), skills/debug/SKILL.md (the protocol draft, the escalation package, the command to promote).
  Review R1-1 added five of them. Not marked: recap's diagram offer, test.md's W/B/U, slice / epic picks.
- **The phrase sits right after the tool name** — `` `AskUserQuestion` — the content in the question text — `` on the
  marker's line, so one insertion fits every site sentence without rewording it.

## Commits

- `528b422` — feat(commands): put the content the human judges into the question text
- `84b3584` — docs: describe the content marker of the choice-prompt sites
- `ce08dff` — chore(plans): bump slice counter to 99

## Follow-ups

- D40 in `brainstorm-decisions.md` carries no slice-098 amendment yet (review R1-4: slice-077 amended it for the
  `sequence` marker); add one when D40 is next touched.
- Known limit (harness header): a new content-judging site without the `content` attribute is caught by nothing — only
  the sites already marked are bound, and the phrase binds text, not the agent's behaviour.

## How (Diagram)

```mermaid
flowchart LR
  R[SKILL.md → Choice prompts: the rule] --> M[29 sites: craft:choice content + phrase]
  M --> A[agent puts the content into the question text]
  A --> Q[AskUserQuestion: content above clickable options]
  H[test-choice-prompts.sh] -.binds phrase + CONTENTS count + rule.-> M
```
