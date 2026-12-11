# Slice 103 — execute-autopilot-lean

> Completed: 2026-12-12
> Commits: efb2f45..126caae (direct on main) · epic: [epic-008 — Lean commands](./epic-008-lean-commands.md)

## What

`commands/execute.md` shrinks from 55 KB to 12.8 KB: the whole autopilot path — a0, the log rule, the master's own
files, ap with the plan gate, who decides what, the budget and cache guards, a1–a5 — is read from
`references/execute.md` (19 more sections, 64 in all) through `scripts/reference-section.sh`, each right before it runs.
Every run now loads the router plus its path's sections: an in-place run about 30 KB instead of 72 KB; an autopilot run
still reads about 88 KB, but step by step. The run behaves as before.

## Why

- The design record sets execute's router at 20 KB at most; slice-102 left the autopilot path in the router on purpose,
  with an interim `ROUTER_MAX` of 56000. The run-wide rules moved too — kept in the router they would have broken the
  target (about 25 KB).
- Markers moved with their sentences (epic decision): the cache-guard arm / disarm blocks and the three typed questions
  now live in the reference, and `test-choice-prompts.sh` admits a typed marker there while still binding it to its arm
  block.
- Walk-through: `/craft:execute <epic> --autopilot` meets the autopilot in step 1b; the `## Sections` list sets the
  reading order: `pre-a1` … `pre-a4`, then `autopilot` and `a0` (the epic branch), the run-wide rules (log, own files,
  who decides, budget, cache guard), `pre-a5` … `pre-a7`, the lock (`step-1`), `ap` with `ap-plan`, `ap-check` and the
  plan gate, then `step-1c`, `sequential`, `s0`, then `a1` … `a5-answer` — the deltas, in hand before any sequential step
  is acted on — and `s1` … `s5`.

## Decisions

- **Router target 20 KB, `ROUTER_MAX` execute 20000** — the design record's target for execute
  (`.claude/project/design/lean-commands.md` → Acceptance); slice-102's 56000 was interim until this slice. Promoted to
  `rules.md` (Stack & Tools, the reference harness).
- **The run-wide autopilot rules move too** (the log rule, the master's own files, who decides what, the budget guard,
  the cache guard — about 13 KB), read once at the start of the run in map order. *Why not* keep them in the router: the
  router would stay at about 25 KB, above the target; and the epic entry names every part of the path.
- **`craft:choice typed` stays bound to its arm block** — rule (b) of `test-choice-prompts.sh` is widened by file
  (`references/execute.md` admitted), never by block: a typed marker outside a `craft:cache-guard arm` block stays red.
- **No behaviour change** (design record, pattern 5) — a bug found on the way is filed, not fixed.
- **The map places the autopilot sections by when they must be in hand** (corrected in review R1-1) — the run-wide rules
  (`autopilot` … `cache-guard-disarm`) after `pre-a4` (a0 runs after A4, before A6 and the lock), `ap` … `ap-gate` after
  `step-1`, and `a1` … `a5-answer` before `s1`, because they change `s1` … `s5`: listed after each step, an agent acted on
  the step before reading its delta (a plain commit at s3, a halt at s4, a4's held-slice rule only after s1). The
  reference keeps the pre-split order (the block between `s5` and `p1`). 19 sections, six of them `####` continuations at
  paragraph boundaries (ap ×3, the cache guard, a2, a5), none splitting a typed marker from its arm block.
- **Harness changes beyond the plan's list** — `test-execute-resume-state.sh`'s "judges the tree through
  tree-dirt-state.sh" pin read the router alone (slice-102 left it so; it passed only because a0's text was still in the
  router) and now reads router + reference; `test-model-enum.sh` drops `commands/execute.md` from its spawn-site and
  declaration-reader lists and counts pointer and fallback at the reference's three spawn sites on joined text (review
  R1-2); `test-choice-prompts.sh` gains a mutation — a typed marker in a third file goes red;
  `test-epic-close-state.sh`'s a5 scope ends at the next `##` / `###` heading (R1-3).
- **Phase-5 evidence** (2026-12-11, `[W]` by the user) — verify-run round 1: 20/21; `usage-state` failed 252/253 on the
  clock-dependent check filed as B45 (a line this slice does not touch), three reruns right after 253/253. Headless probe
  (`CLAUDE_CODE_DISABLE_BACKGROUND_TASKS=1 claude -p "/craft:execute epic-001 --autopilot (headless probe …: run until
  the run-start briefing (a1) is printed, then stop — spawn no builder)" --plugin-dir <repo> --permission-mode
  acceptEdits`, Bash limited to named commands, `Task` / `Agent` disallowed; a scratch git repo with an epic of one
  hand-planned slice), run before review R1-1 moved `a1` … `a5-answer` ahead of `s1`: the agent read `pre-a1` …
  `pre-a4`, `autopilot`, `a0`, `autopilot-log` … `cache-guard-disarm`, `pre-a5` … `pre-a7`, `step-1`, `ap`, `step-1c`,
  `sequential`, `s0`, `s1`, `a1` through the reader — the map's order then — created the epic branch, took the lock,
  skipped ap (hand-planned, `GATE=hand`), printed the briefing unchanged, logged `run started` and released the lock.
  Probe artifact: the nested session inherited this session's `CLAUDE_PROJECT_DIR`, so `tree-dirt-state.sh` first judged
  the CRAFT repo; start a probe with `env -u CLAUDE_PROJECT_DIR`. Unshown: the builder spawn, the landing, a5.
- **Probe scope** — the headless probe shows the reading up to the a1 briefing; the builder spawn, the landing and a5
  are left to the harnesses and the user's hand-run autopilot run before the release (epic decision, 2026-12-09).
- Review round 1 (1 Heavy, 4 Light, all fixed in-phase) caught the map order (R1-1, above), a model-enum check that no
  longer bit on ap's spawn sites, a too-wide a5 scope in test-epic-close-state, a stale "(below)" in Pre-flight and two
  CLAUDE.md harness descriptions still naming commands/execute.md. B45 went red twice more during the slice (verify
  round 1 and the commit's A4 run) and green on every rerun.

## Commits

- `efb2f45` — feat(commands): read the autopilot run from references/execute.md
- `126caae` — docs: describe the lean autopilot run

## How (Diagram)

```mermaid
flowchart LR
  R["commands/execute.md<br/>router 12.8 KB · 1b"] --> P["pre-a1…a4"]
  P --> A0["autopilot · a0<br/>epic branch"]
  A0 --> RW["run-wide rules<br/>log · own files · who decides<br/>budget · cache guard"]
  RW --> L["pre-a5…a7 · step-1 (lock)"]
  L --> AP["ap · ap-plan · ap-check<br/>ap-gate"]
  AP --> C["step-1c · sequential · s0"]
  C --> D["a1 … a5-answer<br/>deltas, read before s1"]
  D --> S["s1 → s5"]
  S --> E["p7 · output-autopilot"]
  P & A0 & RW & L & AP & C & D & S & E -.->|reference-section.sh| X["references/execute.md<br/>64 sections ≤ 3,900 B"]
```
