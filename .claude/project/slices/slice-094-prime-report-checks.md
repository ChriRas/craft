# Slice 094 — prime-report-checks

> Completed: 2026-12-09
> Commits: a01ad59..de80fab (on main, no PR) · epic-007 entry `prime-report-checks` · epic archive: epic-007-lean-prime.md (once the epic closes)

## What

`scripts/prime-report.sh` runs every deterministic check of `/craft:prime` in one call and prints the finished status
lines in the format the human reads every session, plus `ACTION=` lines telling the agent where to ask or abort. Before,
the agent called about ten helpers one by one and mapped their output to lines from roughly 40 KB of prose rules. The new
harness `scripts/test-prime-report.sh` (153 cases) forces every status-line variant through stub helpers, runs the abort
and a full parse under a real `/bin/bash` 3.2, checks the block byte-equal, read-only by checksum, five mutations red and
a real run against this repo. `commands/prime.md` does not call the script yet — epic-007's `prime-md-lean` switches it.

## Why

- The mapping rules are fixed logic, not judgment: as code they are testable and cost no context at session start
  (design record `.claude/project/design/lean-prime.md`: prime.md is 54,810 bytes ≈ 14k tokens, injected every session).
- What only the agent can do stays with it — the context-mode probe (an MCP call, passed in as an argument), the project
  line, the Rules ↔ State drift check (a judgment over free-form rules) and the slices — marked by `SLOT=` lines so the
  block's order stays the script's.
- The script writes nothing, so every offer that writes stays a Level-1 question; it keeps no copy of another helper's
  values — model values, budget and flow mode are read from their sources at run time.

### Walk-through

The agent calls the script with the project, the plugin root and its context-mode result. The script checks the tools
first; anything missing yields only `✗` lines naming every missing tool, `ACTION=abort-missing-tools` and exit 20.
Otherwise it runs the checks in the block's order — plugin version, runtime drift, tools, stack-pack, agent models,
language, profile, budget, read-only context, gitignore, delete-safe, statusline — and marks four `SLOT=` places for the
agent's own lines. Last come the offers as `ACTION=` lines with `DATA=` lines (e.g. which helper runs `--apply` on a yes).

## Decisions

- **prime.md stays unchanged in this slice** — the script is observable on its own from the CLI; prime switches to it in
  `prime-md-lean`. Until then prime.md's prose and the script both state the mapping rules — a known, temporary double
  that entry 3 removes (the epic plan records that the switch must carry later prose changes over, review R1-3). *Why
  not* switch now: the switch is the epic's own slice, with the reference file and the harness pins.
- **context-mode is passed in, not probed** — `ctx_stats` is an MCP call a shell script cannot make;
  `--context-mode <version|ok|missing>` carries the agent's result so the abort still lists every missing tool at once.
- **The script may use bash ≥ 5 and python3** — it is run by the agent's Bash tool, never by a hook. (Promoted in part:
  rules.md → Bash baseline now states the 3.2 duty up to the abort — see the last decision.)
- **The profile enums move into the script** — prime.md step 4d lists them in prose today; the script becomes their
  holder for prime, and the copy in prime.md goes with `prime-md-lean`. `Slice Flow → Mode` stays `flow-state.sh`'s, the
  budget values `usage-state.sh`'s, the model values `model-defaults.md`'s — read, never copied.
- **The Rules ↔ State drift check is out of the script** (epic decision) — the agent's judgment stays in prime.md.
- **Output contract: block lines, `SLOT=`, `ACTION=` + `DATA=`** — the block in prime's Output Format order;
  `SLOT=project|drift|baseline|slices` where the agent inserts its lines; an offer's data in
  `DATA=<id> <KEY>=<value to end of line>` lines, because values may hold spaces. The abort prints only `✗` lines and
  exits 20. *Why not* an inline key=value payload on the ACTION line: a settings path or a proposed command breaks it.
- **Anchors are slugs, not step numbers** — `tool-health`, `read-only-context`, `local-state-gitignore`, `delete-safe`,
  `statusline-tap`; `prime-md-lean` creates those sections in `references/prime.md`.
- **An invalid profile value is reported as written** — "reported, never corrected", as `flow=invalid` already shows the
  raw verdict; the ⚠ line beside it names the allowed values.
- **Deviations from prime.md's prose, on purpose** (review R1-4) — `prime-md-lean` states them as the rules: (a)
  `agents/` and `model-defaults.md` fall back to the project root only in CRAFT's own repo; (b) a profile without
  `> Preset:` reports the preset `custom`; (c) a new line `⚠ Profile, language and agent-model checks incomplete:
  <cause>` when the python step fails or `example-regions.sh` is missing — without that helper there is no answer to
  "is this an example?", so no profile is read; (d) `⚠ Override line not parseable` sits before the unknown-agent line.
- **An agent without `model:` is shown as `session`** — prime.md 4b says "missing means session model" but names no
  token; no shipped agent lacks the key today.
- **Everything up to the missing-tools abort must parse and run under `/bin/bash` 3.2** (review R1-1) — that abort is
  how an old bash is reported. The python source is read with `read -d ''` instead of a heredoc inside `$( … )`, which
  bash 3.2 cannot parse. Promoted `[R]` to rules.md → Bash baseline.

## Commits

- `a01ad59` — feat(scripts): add prime-report.sh, prime's deterministic checks in one call
- `b8cded4` — docs: register the prime-report harness
- `65893ad` — docs(design): add the lean-prime design record for epic-007
- `de80fab` — chore(plans): bump slice counter to 95 and epic counter to 8

## How (Diagram)

```mermaid
flowchart LR
  A[Agent: /craft:prime] -->|--context-mode| S[prime-report.sh]
  S --> T[check-toolchain]
  S --> H[drift · flow · usage · readonly · gitignore · delete-mode · statusline]
  S --> M[model-defaults.md · agents/ · craft-profile.md]
  T -->|missing| X[✗ lines + ACTION=abort · exit 20]
  H --> B[status lines in Output Format order]
  M --> B
  B --> L[SLOT= project · drift · baseline · slices]
  B --> O[ACTION= + DATA= offers]
  L --> A
  O --> A
```
