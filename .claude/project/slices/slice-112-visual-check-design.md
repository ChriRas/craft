# Slice 112 — visual-check-design

> Completed: 2026-12-17
> Commits: 646f23e..40925a9 (direct on main) · epic-009 (autopilot-browser-pruefung), entry 2 · D44 · design record `.claude/project/design/visual-check.md` → `## Decided`

## What

Epic-009 now has its blueprint: every open question of principle about the browser check is decided — the design
record's nine plus F10's two (when it runs, a design reference) — as D44 in the decision log and as `## Decided` in
`.claude/project/design/visual-check.md`, each answer with the epic entry that builds it. The remaining five entries can
be planned without a question of principle.

## Why

- Twice an autopilot presented an epic with visible UI defects as done while every check was green: D35 checks function,
  not rendering, and a memory rule did not stop a5. Hence the guiding decisions: the check is a step of the flow, not
  prose; an agent of its own does it, so the builder does not sign off its own work; a5 is locked mechanically without
  evidence; what cannot run stops.
- Real credentials stay the human's (F10), a public seed account is no secret; test data is asked for while the human is
  there anyway (the plan gate), so the unattended run does not halt.
- The login was revised after review R1-1: a session kept as a `--state` file inside the project cannot be both a
  guarded secret and usable by the check, so agent-browser keeps it outside the project under a key (`--restore`), and
  F11 stays unchanged.

## Walk-through

Whoever plans the next entry (`/craft:plan` or a `slice-planner`) reads the epic plan, whose Decisions point to D44 and
mark the login tension resolved; from there to the design record's `## Decided`, where each of the eleven items names
its answer and the entry that builds it (Checker → `slice-visual-check`, Demo → `acceptance-demo`, …); the reasoning is
D44, which D35 and D21 point to, and what D44 leaves to a building slice stands under its *Not decided here*. A
structural check (verify-run, 6/6) makes sure no item is missing and the range reads D1–D44.

## Decisions

- **The decisions are taken in Phase 4, one question per item, not in the planning dialog** (user) — the plan fixed the
  list of items and the structural check; the answers were the build's output.
- **"When it runs" and "a deviation from a design reference" joined the design record's nine open items** — both open in
  F10's notes but missing from the record's `## Open` list; the first decided that the interactive flow (`/craft:test`
  5a) gets the check too.
- **The `## Decided` bullets carry fixed bold keys** (D35, Checker, When, UI detection, Evidence, Loop cap, Login, Test
  data, Demo, Design reference, Cannot run) so the structural check finds each answer by command. *Why not* a check on
  the prose: rules.md → "checked by command, not asked for in prose".
- **The user's answers, rounds 1–3** — D44 new, extending D35 (and D21's 5a); an agent of its own (working name
  `ui-checker`, opus) with fresh context; per slice before Phase 8, once per epic before a5, and in interactive 5a; UI
  detection by stack-pack paths plus a plan field, in doubt UI; evidence in `## Visual Evidence`, screenshots under
  `.craft/visual/<id>/`, gitignored; loop cap 3; test data asked at the plan gate and kept in the project's seed; the
  demo headed with `--input-mode smooth`, a chat line per step and a recording; a design reference compared in words;
  a check that cannot run is a hard stop. The full record is D44.
- **D44 fills in one detail the dialog did not ask** — the Vision's "fresh evidence" before a5 is written as "a passed
  epic check newer than the epic branch's last commit" (the design record's proposal); the exact format stays
  `epic-visual-check-gate`'s.
- **intent.md's range moved to Phase 9's `[I]` promotion** — `/craft:build` does not edit intent.md (as in slice-083);
  promoted here: D1–D44.
- **Login re-decided after review R1-1** (user) — without a seed account `agent-browser --restore <project key>`, the
  session kept by agent-browser outside the project; CRAFT names a key, never a file, so the check needs no guard
  exception; `AGENT_BROWSER_ENCRYPTION_KEY` recommended. *Why not* a `--state` file under `.craft/` (round 2's answer):
  registered as a secret file, the guard denies every Bash call naming it, the check's own included; unregistered it is
  open to Read. Round 2 of the review widened the stated residual risk (R2-1): encryption protects the file at rest, not
  against the agent, which could print the session through `cookies` / `storage` / `eval` — keeping it out of the
  context is handed to `slice-visual-check`.
- **Review round 1 → loop-back to Phase 4** (user) — R1-1 (Heavy + needs-rethinking, the login) routed back; holds in
  round 2.

## Commits

- `646f23e` — docs(decisions): add D44, the browser check before hand-over
- `ffa2d4c` — docs(design): record the visual-check decisions
- `40925a9` — chore(plans): bump slice counter to 113

## Verification

Phase 5 on automated evidence (rules.md → Workflow Rules): the plan's verify block run by `verify-run.sh` (rounds 1–4,
each pass 6/6; two checks sharpened after R1-6 and shown red on a mutated copy), `test-docs-site.sh` green; the human
read D44 and answered [W] twice (before and after the login loop-back). Phase 8: round 1 — 1 Heavy + needs-rethinking
(R1-1, the login; looped back to Phase 4) and 7 Light + Local, fixed in-phase (fix cap 5 exceeded by 2 small fixes);
round 2 — R1-1 to R1-8 hold (the guard checked with real PreToolUse events), 3 Light + Local, fixed in-phase.
Before the commit: `test-docs-site.sh`, `test-toolchain-check.sh` (121 passed) and `claude plugin validate .` green.
