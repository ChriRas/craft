# Slice 114 — ui-checker

> Completed: 2026-12-18
> Commits: 50b8814..a89635f (direct on main) · epic-009 (autopilot-browser-pruefung), entry `ui-checker` (the second of the three entries `slice-visual-check` was split into) · D44

## What

`/craft:test` now checks a slice's pages before the human gets the demo: for a plan with a `<!-- craft:visual -->`
block, 5a measures the pages, then a new `ui-checker` agent judges the screenshots and walks the Try-this steps in a
browser itself; its findings, each Heavy or Light, are shown before the demo and recorded in the plan. Before, CRAFT
could only measure whether a page overflowed its screen — whether it looked right and did what the plan promised, nobody
checked before the human did.

## Why

Twice an autopilot reported a broken UI as done, because no step looked at the running page (D44). The builder does not
sign off its own work, so a separate agent with a fresh context judges. What is mechanical stays in scripts: a helper
numbers the findings, reads the clock and derives the verdict, never the agent; a measured overflow the checker passes
over in silence is doubt, never a pass. The agent is to reach the browser only through a wrapper that lets no cookies,
storage or session through, loads none of the human's agent-browser config and cannot be used around the user's deny
rules — a rule held only in prose did not hold before; that the agent takes no other way is, for now, its instructions'
rule and not enforced (R1-4, a follow-up). The login was split off into its own epic entry (`ui-checker-login`) to keep
the diff reviewable.

## Walk-through

The human runs `/craft:test`. 5a first runs `visual-measure.sh`: overflow per page at 768–1920 px with a screenshot each,
and the block's new `design` line checked (inside the project, an existing file, no secret) and handed on as `DESIGN=`.
Then 5a starts the demo's server and spawns `ui-checker`, which answers every measured `fail` with a finding or a
dismissal, looks at every screenshot, walks the Try-this steps through `visual-browser.sh`, puts the design reference
beside the screenshots and writes its lines into `.craft/visual/<slice-id>/run-<r>/checker.md`.
`visual-findings-state.sh append` turns that file into a `### Check <c>` round under `## Visual Evidence` and derives
`pass` / `fail` / `cannot-run`. The human sees the Visual check block; on `fail` or `cannot-run` they choose: go on to the
demo, or stop.

## Decisions

- **The login is split off into a new epic entry `ui-checker-login`** (user) — the seed account (D44 → Login) included;
  until it lands, a block with a `login` line reads `cannot-run` in 5a. *Why not* all in one slice: agent, 5a and design
  reference were already a full diff to review.
- **The checker judges and walks** (user): besides the measure's screenshots it plays the plan's Try-this steps at
  1280 px, a screenshot per step, against Expected; a step it cannot carry out is Heavy.
- **Checker findings live under `## Visual Evidence`, not `## Review Findings`** (user): a `### Check <c> — <UTC> · run
  <r>` round, IDs `V<c>-<n>`, Heavy / Light; `pass` means no Heavy finding.
- **Intended clipping (slice-113's R2-8) is dismissed by the checker from the screenshot, with its reason** — no grammar
  exemption.
- **The design reference is a `- design :: <path|url>` line in the `craft:visual` block**, checked by `visual-measure.sh`
  (inside the project, existing, not secret) and opened by nobody there.
- **The checker writes its lines into a file, the helper writes the plan** — `visual-findings-state.sh append` numbers,
  stamps and derives; the agent has `Write`, never `Edit`, and its checker-file format is bound to the helper's header.
- **The verdict is derived, never read** — pass only without a Heavy finding, a malformed line or an unanswered measured
  `fail` (a finding at that `<width>/<mode>` or a dismissal answers it); `state` derives it again, and since review R1-5
  reads a check older than the plan's last Run as stale (`VERDICT=none`).
- **The checker reaches the browser only through `scripts/visual-browser.sh`** — an allowlist of commands and flags,
  screenshots only into the evidence directory, `open` with one http(s) or in-project, guard-approved file:// URL, an own
  session, every call judged against the user's deny / ask rules in its full and its bare form (D34).
- **Every CRAFT browser call loads an empty config of CRAFT's own** (review R1-1) — `visual-browser.sh --neutral-config`
  writes `.craft/visual/neutral-config.json` (`{}`) afresh before every call, passed as `--config`, which replaces
  `~/.agent-browser/config.json` and `./agent-browser.json` (probed on 0.41.0). The dropped `AGENT_BROWSER_*` list has
  one home, `visual-browser.sh --dropped-env` (now with `CONFIG` and `NAMESPACE`); `visual-measure.sh` reads both.
  For `ui-checker-login`: a namespace or state directory from the human's config no longer applies to CRAFT's calls.
- **`ui-checker` runs on opus with the 5m cache TTL** — one short burst, it never waits on the human.
- **`scripts/test-model-enum.sh` stays untouched** (frozen): the new spawn site in 5a is bound in
  `test-visual-findings-state.sh` instead, recorded as a known limit in `model-defaults.md` (the `skills/debug` precedent).
- **5a starts the demo's server after the measure, before the checker**; Stop stops it again. Interactive only — Subagent
  Mode does not run the visual check yet (`visual-check-loop`).
- **The pinned minimum agent-browser 0.38.0 stays** — checked against the upstream CHANGELOG.
- **Planned from the working tree's slice template**, not the installed 2.3.0 copy.

## Commits

- `50b8814` — feat(scripts): add visual-browser, the checker's door to agent-browser
- `9e04881` — feat(test): judge the visual check with a ui-checker agent in /craft:test 5a
- `a1a5122` — docs: list the visual-findings harness, thirty-six in all
- `a89635f` — chore(plans): bump slice counter to 115

## Follow-ups

- R1-3 Light · Rethink · the inside-the-project / secrets-guard check runs on `open` only — a later navigation (a click
  on a link to ../.env, a dev server serving the project root) can render a secret file into a screenshot the agent
  reads, and the mask cannot mask an image
- R1-4 Light · Rethink · "only through the wrapper" is held by prose alone: ui-checker has unrestricted Bash, nothing
  stops a direct `agent-browser cookies` / `eval` / `state save` after a REFUSED= — a candidate for ui-checker-login's
  --action-policy or a PreToolUse check
- (found at commit) `test-visual-measure.sh`'s SIGTERM case matches `sleep 4247` — unusual, but not unique to the run:
  two concurrent runs of the harness can answer each other's `pgrep`. Apply the rules.md convention promoted here
  (*A harness never finds a process by a name another process can carry*).

## Verification

Phase 5 on automated evidence (rules.md → Workflow Rules): the verify block run by `verify-run.sh` — rounds 1–3 fail
5/6, each on one `test-visual-measure.sh` case, which the harness now names before `RESULT:`: its server case matched any
`sleep 30` on the machine, here the session's own polling loop (fixed, the rule promoted to rules.md); round 4 pass 6/6;
round 5, after the review fixes, pass 6/6. A headless probe of `/craft:test` (sonnet, a working-tree copy without
`hooks/`) on a broken fixture page — a 900 px table in a 600 px card, the total line missing: the Visual check block came
before the demo, V1-1…V1-4 named the overflow, V1-5 (Heavy) the missing total, the helper derived `fail · heavy:4`, then
the go-on / stop question; the transcript shows only the working-tree plugin and no REFUSED=. Not shown: a real
AskUserQuestion click in 5a, and a `login` line in a real run (pinned only). The human answered [W]. Phase 8: round 1 —
R1-1 Heavy + Local (the human's agent-browser config) and R1-2, R1-5, R1-6 Light + Local fixed in-phase, each with
harness cases and a mutant that goes red; R1-3, R1-4 follow-ups.

## How (Diagram)

```mermaid
sequenceDiagram
    actor H as Human
    participant T as /craft:test 5a
    participant M as visual-measure.sh
    participant C as ui-checker
    participant B as visual-browser.sh
    participant R as visual-findings-state.sh
    H->>T: /craft:test
    T->>M: measure the block's pages
    M-->>T: RESULT, ROUND, DESIGN (round + screenshots in the plan)
    T->>C: spawn (brief: plan, run, steps, Expected)
    C->>B: walk the Try-this steps (allowlist, own session)
    C-->>T: CHECKED … checker.md
    T->>R: append --run r --from checker.md
    R-->>T: VERDICT, FINDING lines (Check round in the plan)
    T-->>H: Visual check block → go on / stop → demo
```
