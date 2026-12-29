# Rules

> How we build, always. Most rules here must be verifiable against State (code,
> configs, manifests); non-verifiable conventions belong in `intent.md`. Exception:
> operational settings consumed by CRAFT commands (e.g. the `## Worktree Settings`
> block) may live here even though they are not State-verifiable. Keep this file
> under ~80 lines.
>
> Language, model-override, and autonomy/commit/merge settings live in the CRAFT
> profile (`.claude/project/craft-profile.md`), not here.

## Stack & Tools

- **Language:** Markdown (commands in `commands/`, skills in `skills/`) + JSON
  (`.claude-plugin/plugin.json`, `marketplace.json`); Bash for `hooks/` and `scripts/`.
- **Bash baseline:** `scripts/` may use bash ≥ 5.0 (the minimum is defined once, in
  `scripts/check-toolchain.sh`); `hooks/`, `scripts/check-toolchain.sh` and
  `scripts/handoff-marker-state.sh` (called by a hook), `scripts/review-findings-state.sh` (called by
  that helper) and `scripts/example-regions.sh` (called by that parser) stay **bash-3.2-compatible** — hooks run
  with whatever bash Claude Code hands them, and only an old-bash-safe hook and helper can report
  an old bash. `scripts/test-toolchain-check.sh`
  asserts it with **two independent detectors**: a bash-4-construct scanner and real
  `/bin/bash` 3.2 runs that fail on shell error text. `bash -n` is no evidence — it accepts
  bash-4 constructs, and a 3.2 run skips a failing command and carries on green.
  `scripts/statusline-tap.sh` is POSIX `sh` (the user's statusline runs it, like a hook).
  `scripts/prime-report.sh` may use bash ≥ 5, but it must still parse under `/bin/bash` 3.2 and run there up to its
  missing-tools abort — that abort is how prime reports an old bash; `scripts/test-prime-report.sh` runs both under a
  real `/bin/bash` 3.2 (slice-094).
- **Test Framework:** none conventional — plugin integrity is checked with
  `claude plugin validate .`. Forty standalone Bash harnesses cover what is
  mechanically checkable; keep all green:
  `bash scripts/test-readonly-context.sh` (read-only guard + sync helper, incl.
  the guard↔helper normalizer agreement and the settings helpers' `GITIGNORED=` verdict for the
  repository-root `settings.local.json`, also in a subdirectory project),
  `bash scripts/test-workflow-status-graph.sh` — asserts the phase graph declared in
  `skills/workflow/SKILL.md` is closed under both Phase-7 configurations, that the
  commands' `craft:writes` / `craft:reads` markers and the table agree **in both
  directions**, and that `/craft:continue` routes each status to the graph's consumer
  (markers are the contract: prose is not checked, because a grep cannot tell a
  prescription from a prohibition),
  `bash scripts/test-docs-site.sh` (docs site in sync with the plugin surface),
  `bash scripts/test-plugin-cache-drift.sh` (plugin runtime vs. working tree, B2),
  `bash scripts/test-toolchain-check.sh` (bash/python3 requirement, OS install hints, hook bash — informational in /craft:prime —, the status-graph harness's bash-only guard, every hooks.json hook a quoted bash command, never exec form (B38)),
  `bash scripts/test-gitignore-sync.sh` (CRAFT local-state gitignore helper, B4),
  `bash scripts/test-handoff-marker-state.sh` (handoff-marker liveness helper + hook, B7; + episodes, B11),
  `bash scripts/test-review-findings-state.sh` (review findings-record parser, B6),
  `bash scripts/test-execute-resume-state.sh` (execute re-run state + tree-dirt helpers incl. the slice-worktree scope, B8/B14/B15),
  `bash scripts/test-plan-landing.sh` (a tracked plan's removal under protected main, B16),
  `bash scripts/test-epic-entry-link.sh` (epic decomposition entry ↔ slice-ID, B12), and
  `bash scripts/test-model-enum.sh` (B17) — the allowed model values are declared once in
  `model-defaults.md` and every marked copy is bound to that declaration in both
  directions; it also holds `fable` out of every shipped agent and the agent frontmatter
  to the cache-TTL rule. The harness never carries a copy of the value **list** itself (it would be
  one more copy) and binds `BOUND_FILES` itself by scanning the tree for markers. **Known limits:** described once, in
  `model-defaults.md` → *How a copy is bound* → *Known limits of the binding mechanism* — slice-047
  closed the ten that block listed, two remain, and neither is a fence problem; not restated here. It proves it bites via
  57 mutation fixtures that must go red and 3 legitimate edits that must stay green, plus a
  positive control. Finally
  `bash scripts/test-example-regions.sh` — the case table for
  `scripts/example-regions.sh`, the single definition of "example, not content" that the four
  scripts above (and, since slice-051, `verify-run.sh`) share instead of each deciding it with its own parity toggle. It was written
  **before** the helper existed, against `scripts/epic-entry-link.sh`'s parser as the reference,
  and it is the contract the helper is judged by.
  Plus `bash scripts/test-delete-safe.sh` (B19, D34) — delete-safe closing:
  the rule detection (`delete-mode.sh`), the close and lock helpers
  (`close-file.sh`, `execute-lock.sh`), the guard's read block on
  `.claude/plans/.closed/`, and the pinned close sites.
  Plus `bash scripts/test-verify-run.sh` (D35) — the autopilot's Phase 5 by command:
  `verify-run.sh` (the verify block, evidence rounds) and the shared, subcommand-aware
  rule matcher `permission-rule-match.sh` that refuses a check before anything runs.
  Plus `bash scripts/test-plan-gate-state.sh` (slice-054) — which plans still await the
  autopilot's plan gate, derived by `plan-gate-state.sh` from the `Planned-by:` marker and the
  log's approval line.
  Plus `bash scripts/test-epic-digest.sh` (slice-057) — the autopilot's epic-end digest,
  generated by `epic-digest.sh` and relayed unchanged by `/craft:execute` a5.
  Plus `bash scripts/test-usage-state.sh` (slice-058) — the autopilot's budget guard: the verdict
  helper `usage-state.sh`, the statusline tap `statusline-tap.sh` and the sites that act on `VERDICT=`.
  Plus `bash scripts/test-statusline-wiring.sh` (slice-059, D36) — the tap's wiring helper
  `ensure-statusline-tap.sh`: every state, the writes on a yes, the round trip, and that the wired command runs.
  Plus `bash scripts/test-cache-guard.sh` (slice-060) — the autopilot's cache guard: the `UserPromptSubmit` hook
  `hooks/cache-guard.sh` (every case under `/bin/bash` 3.2 too), the arm / disarm helper `cache-guard-marker.sh`, the
  profile key, and the sites that arm and disarm it.
  Plus `bash scripts/test-epic-close-state.sh` (slice-061, slice-062, slice-068) — whether `/craft:commit` may close a finished
  epic (autopilot or sequential) and whether its close is already in flight (`closing`): the helper
  `epic-close-state.sh` against real git fixtures, the epic archive template, and the sites in `commit.md`
  (both passes of the PR path, the close branch) / `execute.md` a5 and s5.
  Plus `bash scripts/test-autopilot-log.sh` (slice-063, B23) — the autopilot log: every
  `## Autopilot Log` line is written by `autopilot-log.sh`, which reads the clock, places the
  line and refuses a slice step before this invocation's `run started` (the lock's `SINCE=`).
  Plus `bash scripts/test-plan-roundtrip.sh` (slice-067, B15) — parallel worktree mode's plan round trip and slice commit:
  `plan-roundtrip.sh` (`in` / `back` / `release`, its self-ignored record) against real worktree fixtures, from the
  hand-in to a landed merge and a removed worktree, in a root and a subdirectory project with and without the CRAFT
  block, plus the sites in `execute.md`, `commit.md` and `slice-builder.md`.
  Plus `bash scripts/test-flow-state.sh` (slice-074, D42) — the auto slice flow's verdict: `flow-state.sh` (mode from
  the profile's `## Slice Flow`, the plan's `Status`, `--from`; `NEXT=` / `STOP=`, doubt means stop) and the sites that carry
  the rule; its status → command map is bound to the phase graph by `test-workflow-status-graph.sh` (FLOW).
  Plus `bash scripts/test-pause-watch.sh` (slice-075, D42; both modes since slice-077) — the pause request: the `UserPromptSubmit` hook
  `hooks/pause-watch.sh` (silent and fail-open; every case under `/bin/bash` 3.2 too), the marker helper
  `pause-request.sh`, `flow-state.sh`'s `STOP=pause-requested` and the sites of the rule, the marked pause-word sentence
  and `commands/pause.md`. The finding (re-test T3, 2026-10-08): the hook did not fire for a message delivered mid-turn, so
  it covers only a pause word sent as a prompt of its own; what the agent does on seeing a word is shown only by the
  interactive re-test.
  Plus `bash scripts/test-choice-prompts.sh` (slice-076, D40 amended) — the click rule's sites: every human-choice site in
  `commands/*.md` and `skills/debug/SKILL.md` names `AskUserQuestion` on a `<!-- craft:choice -->` line, the cache-guard stops
  carry `<!-- craft:choice typed -->` in the block of their arm marker, the dependent-question sites carry
  `<!-- craft:choice sequence -->` with a fixed phrase (slice-077; their count is declared too), the content-judging sites
  carry `<!-- craft:choice content -->` with the phrase `the content in the question text` (slice-098; their count is declared
  too), the site count per file is declared, and the legend
  scan holds an unmarked `[A]/[B]` menu out.
  Plus `bash scripts/test-worktree-kinds.sh` (slice-078, B33) — which linked worktrees are CRAFT's (`worktree-kinds.sh`:
  a `slice-<NNN>` / `epic-<NNN>` token on the branch); `/craft:commit` steps 0–2 and `/craft:execute` P5–P7 read it; A6 (slice-079) and In-place-finalize (slice-080, with the start branch Mode Detection holds) read the detected mode.
  Plus `bash scripts/test-autopilot-briefing.sh` (slice-069, B27) — the autopilot's run-start briefing: the whole
  block, its "Stops for you at" lines included, is printed by `autopilot-briefing.sh` and relayed unchanged by
  `/craft:execute` a1 and the plan gate.
  Plus `bash scripts/test-stack-packs.sh` (slice-083, D43) — the stack-pack contract, defined once in its header and
  checked on every `skills/stack-*/` and the template `templates/stack-pack/`, plus `/craft:onboard`'s detection table
  (coverage, precedence pairs, `none` last). Since slice-120 also C8: every pack's `references/ui.md` declaration.
  Plus `bash scripts/test-ui-paths.sh` (slice-120, D44 → Which slices) — the UI-path match and its lock:
  `scripts/ui-paths-state.sh` matches the pack's pages against what the slice changed, `visual-findings-state.sh land` holds a
  slice that names none of them; the human's release and its log line, the way out by `[W]`, doubt, and the call sites.
  Plus `bash scripts/test-prime-report.sh` (slice-094, epic-007) — `/craft:prime`'s deterministic checks in one call:
  `prime-report.sh` maps the helpers' output to prime's status lines and `ACTION=` lines; every line variant is forced
  through stub helpers, plus the block order, read-only, mutated copies and a real run against this repo; since
  slice-097 also `scripts/knowledge-index.sh`, the index prime and plan load instead of the knowledge files.
  Plus `bash scripts/test-reference-sections.sh` (slice-099, epic-008) — `scripts/reference-section.sh`, the one reader
  of an anchored section of `references/<command>.md`, and the format of every reference file: anchors unique and
  directly above a heading, each section at most 3,900 bytes, no exemption. Since slice-100 a lean router lists its
  sections under `## Sections`; the map must name every anchor of its reference and no other, and the router stays
  within the size `ROUTER_MAX` declares. Since slice-101 `/craft:commit` too (`ROUTER_MAX` 15000); since slice-102
  `/craft:execute`, its autopilot path since slice-103 (`ROUTER_MAX` 20000); since slice-104 `/craft:onboard`
  (`ROUTER_MAX` 8000); since slice-105 the workflow skill, `skills/workflow/SKILL.md`, as the router of
  `references/workflow.md` (`ROUTER_MAX` 15000); the mutation copies hold only the file they
  change. In a router's reference every heading after the first anchor sits directly below an anchor: a
  sub-heading inside a grouped section is a bold line, since a section ends at the next heading of any level
  and the reader would drop the rest (slice-104, checked by the harness).
  Plus `bash scripts/test-secrets-guard.sh` (slice-106, F11) — the secrets guard: `hooks/secrets-guard.sh` (every verdict
  against real secret files carrying a canary, the canary in no output, fail-closed paths, dev access — slice-107, F14: `ask`
  for a declared dev file that passes every check, `deny` for each failed one, the prompt in the chat language, `remember=always`
  recorded by `hooks/dev-access-approve.sh` — under `/bin/bash` 3.2 too), its own
  `hooks.json` entry with `"onFailure": "block"`, and the marked rule sentence (`craft:secrets-rule`) bound from the
  Senior-Developer baseline into each `agents/*.md`.
  Plus `bash scripts/test-secrets-setup.sh` (slice-108, F15) — `scripts/secrets-setup.sh`, which writes the human's
  secret-files and dev-access answers from `/craft:onboard` and `/craft:prime` (step 4i): fixture git repos, the sections
  taken from the template (placeholder replaced in place), the dev file created with its header only (mode 600,
  gitignored, never overwritten, never opened when it exists), a real Read event against the guard answering `ask`,
  real Bash events in which the guard passes only the plain helper call naming an existing dev file or pattern (B1),
  every refusal writing nothing, and mutated template / guard copies proving the helper keeps no copy of either.
  Plus `bash scripts/test-secrets-mask.sh` (slice-110, F13) — the secrets mask: `hooks/secrets-mask.sh` runs
  `hooks/secrets-guard.sh --mask` on every tool's output; real PostToolUse events in the shapes a headless probe captured
  (Bash, Read, Grep, MCP content blocks, a failed call's string) against fixtures of real secret files (dotenv in its
  forms, PEM in a key file and inside `.env`, a bare value, nested, CRLF, a worktree, a project outside git), each value a
  canary: the output equals the input with exactly those values masked as `‹masked:KEY›` (secret by key name or
  randomness); what stays (harmless values, the dev file passing the guard's dev checks, what `.env.example` publishes,
  short values, a dangling symlink, no hit = no output), fail-closed withholding, a time bound, the hooks.json pin and
  mutated guard copies — under `/bin/bash` 3.2 too.
  Plus `bash scripts/test-visual-measure.sh` (slice-113, D44) — the browser check's measurement:
  `scripts/visual-measure.sh` reads a slice plan's `<!-- craft:visual -->` block, judges the server and browser
  commands against the user's deny / ask rules, and measures horizontal overflow per page × width × mode with
  agent-browser into `## Visual Evidence`; a check that cannot run reads `cannot-run`, never a pass. Since slice-121 the
  seed account's form login too (`scripts/visual-form-login.sh`: origin checked before anything is typed). Against a stub
  and in a real browser run (SKIP when agent-browser is unusable).
  Plus `bash scripts/test-visual-findings-state.sh` (slice-114, D44) — the browser check's judgement: the
  `ui-checker`'s round written by `scripts/visual-findings-state.sh` (helper clock, `V<c>-<n>` IDs, the verdict derived —
  a malformed line or an unanswered measured fail is doubt), `scripts/visual-browser.sh` (the checker's one door to
  agent-browser: allowlist, own session, the user's rules in both forms) and the pins on `/craft:test` 5a and the agent.
  Plus `bash scripts/test-epic-visual-gate.sh` (slice-117, D44) — the epic check before the autopilot's merge
  question: `visual-measure.sh --collect` carries each landed slice's block into the epic plan, and
  `visual-findings-state.sh gate` locks a5 until a passing check (or the human's `accept`) is newer than the epic
  branch's last commit outside `.claude/plans/`; against real git fixtures, with the pins on a3-visual,
  a4-epic-check and a5.
  Plus `bash scripts/test-demo-steps-state.sh` (slice-118, D44 → Test data) — the demo steps and their data:
  `scripts/demo-steps-state.sh` reads a slice plan's `<!-- craft:demo -->` block (`none`, what exists, `missing:`,
  `seed: → <file>` covered only by its `Seed:` sub-task); open data counts as `DEMO_OPEN` in `plan-gate-state.sh` and
  holds the autopilot's plan gate; with the pins on `/craft:plan` 3b / P7 / Subagent Mode, 5a, a3 and the `ui-checker`.
  Plus `bash scripts/test-acceptance-demo.sh` (slice-119, D44 → The hand-over) — the acceptance at a5: the brief and the
  click list (`epic-digest.sh --brief` / `--scenarios`), `visual-browser.sh --demo`, `scripts/visual-demo.sh` against a
  stub and in a real headless run with its recording, and the pins on a5 / a5-acceptance; since slice-122 also with a slice plan
  for `/craft:test` 5a's choice, with the pins on `commands/test.md` and the shared `demo-drive`.
  A marker moves into `references/<command>.md` with the sentence it binds (`craft:writes` / `craft:reads`,
  `craft:choice`, `craft:pause-word`, `craft:flow`, the cache-guard arm blocks), and every harness that reads the
  command reads its reference as part of it (epic-008): a marker left in the router, apart from its procedure, binds
  nothing.
- **Lint / Format:** none enforced.
- **Static Analysis:** n/a.
- **Package Manager:** n/a — distributed as a Claude Code plugin.
- **Required companion tools:** context-mode, agent-browser, git, gh, bash ≥ 5.0, python3
  (verified by `/craft:prime` pre-flight).

## Workflow Rules

- This repo dogfoods CRAFT — its own development runs through the CRAFT phase loop.
- This is a plugin-authoring project — Markdown/JSON/Bash assets, not classic
  runtime software. Testing is minimized to what is technically meaningful
  (`claude plugin validate`, structural checks); there is no behavioral test suite.
- Phase 7 (Refactor) is dropped from this project's workflow — freshly authored
  Markdown rarely has accumulated structure to improve.
- Phase 5 runs on automated evidence, not a hands-on sandbox exercise: harnesses,
  helper runs and (where cheap) headless `claude -p --plugin-dir` probes are presented
  as an evidence report, and the human answers W/B/U on it. Compensated by a two-pass
  Phase 8 (rubric review + scenario walk-through of changed command prose). The agent
  must request a real human test for: fail-open hooks, destructive git/worktree paths,
  settings/permission writes, interactive-only behavior, and any surprising probe result.
- Headless probes run from a scratch copy, never inside this repo, **one at a time and one fixture
  per parent directory** (concurrent sessions knocked out context-mode in slice-033; a probe's
  reviewer strayed into a sibling fixture in slice-034). A probe that must write `.claude/plans/`
  needs `--permission-mode bypassPermissions` confined to the scratch fixture — `acceptEdits`
  refuses those writes. When the prime gate is not under test, the probe's plugin copy omits
  `hooks/` and the fixture pre-creates `.claude/plans/.primed`. A probe never selects `fable`
  (or any model that may bill usage credits): `-p` bills credits without asking — probes run
  on a model the plan includes (slice-044). A probe verdict never rests on the probed agent's own
  report — hook logs, marker files and transcripts decide (slice-045: a worker misreported its wait).
- **A human test of changed command prose proves it ran the working copy** — the session transcript references the
  `--plugin-dir` path, never `plugins/cache/craft`; a session started without the flag runs the installed release
  (slice-062: the first interactive attempt did, and read like a broken slice).
- Architectural decisions are banked in `brainstorm-decisions.md` as `D<N>` entries
  before they are implemented.
- Commit messages follow Conventional Commits — `<type>(scope): subject` (D9).
- No `Co-Authored-By` trailer in commits.
- Durable-state files are changed only with explicit human confirmation — the agent
  proposes, never silently mutates.
- **A number that describes a run is read off that run, never derived by reasoning** —
  fixture counts, check counts, diff sizes — and every place that ships it is corrected in one
  pass. Five recurrences in slice-046, the last of them on the published docs page in both
  languages, in the very entry claiming the number had been "corrected by counting".
- **What an agent must carry or read out verbatim is checked by command, not asked for in prose** —
  a copy into an archive, a list read into a digest. "As written" and "read it with `grep`" did not
  bind the agent: slice-056's probes dropped a carried line (probe 1) and skipped a prescribed read
  twice (probes 3, 4). The command matches at the line start, so a mere mention never counts.
- **A slice's verify block names `test-model-enum.sh` only when the slice touches what it binds** —
  `model-defaults.md`, `agents/`, or a file carrying a `craft:model-enum` / `craft:spawn-enum` marker. It runs
  8–10 min (57 mutation fixtures, each a full repo copy) and then needs `timeout=1200`; every other harness
  takes seconds (slice-054). Phase 8 and a release still run it in full.
- **A test harness that has never been executed is a claim about a test, not a test.** Three
  of slice-046's four Phase-5 fixtures were wrong on their first real run; none would have
  surfaced by rehearsing the protocol on paper.
- **Phase 8 is calibrated to real risk** (2026-09-29, after slice-046's nine rounds; plugin-wide
  since slice-052). The Heavy threshold and the round cap are CRAFT's own now —
  `agents/code-reviewer.md` → 3 and `/craft:review` → Pre-flight step 4 / Step 7's cap route.
  This project adds:
  - **No automatic new slice.** An escalation becomes a roadmap entry and is prioritised there;
    a new slice starts only on the human's explicit decision.
  - **Harnesses are staleness detectors, not security boundaries** — no hardening against a
    deliberately misleading author. `scripts/test-model-enum.sh` is frozen: defect fixes only.

## Code Conventions

- Commands live in `commands/<name>.md`; skills in `skills/<name>/SKILL.md`.
- Commands that mutate durable state outside the session carry Pre/Post-Assertions (D24).
- All command cross-references use the full `/craft:` namespace.
- Command prose that follows another command's steps by `Read`ing its file must hand over the
  resolved plugin root: Claude Code substitutes `${CLAUDE_PLUGIN_ROOT}` only in the loaded command's
  own content and does not export it to the Bash tool (slice-035, R1).
- Every place that writes `.craft/handoff.md` carries `<!-- craft:handoff status=<s> plan=<p> -->`
  next to the write (`plan=-` for `failure`); `scripts/test-handoff-marker-state.sh` binds the
  markers to the helper's pairing and pins the exact writer and reader sets — a new writer is added there
  deliberately (slice-036). Every non-failure writer also writes the marker's `Episode:`, and every
  `Status: paused` writer the pause record (`skills/workflow/SKILL.md` → Pause record); the harness checks
  both by proximity (slice-042).
- **A pointer's own unreachability handler cannot live behind that pointer.** An agent that
  needs the handler is by definition one that could not read the file the pointer targets, so
  that one sentence is stated at *each* reader and bound there. It is the deliberate exception
  to the tabu above, not a regression against it — and it is bound so a later de-duplication
  pass goes red instead of silently reinstating the silence (B-R7-1, slice-046).
- **No removal command in a line an agent issues** (slice-050). A helper keeps its own `rm` (its
  temp files) inside the script file; a command line the agent issues — Bash, `ctx_execute` —
  never carries one, not even inside a heredoc: a user's `Bash(rm:*)` rule and context-mode's
  PreToolUse hook match the text, whatever the line actually does.
- **A hook command quotes the plugin root and never uses `args`** (B38, slice-082): every `hooks/hooks.json` entry is
  `bash "${CLAUDE_PLUGIN_ROOT}/hooks/<name>.sh"`. Unquoted, a plugin path with a space splits it and the hook never
  starts (the read-only guard then fails open); the exec form (`args`) is out because a Claude Code older than 2.1.139
  most likely drops `args` and runs a bare `bash` on the hook payload. `scripts/test-toolchain-check.sh` binds it.
- **A harness never pipes into an early-exiting grep** (B46, slice-109): under `set -o pipefail` a `grep -q` / `-l` /
  `-m` that stops at its first match leaves the producer writing into a closed pipe — SIGPIPE, exit 141, a red check
  that flakes with file size and load. Give grep the files, or the text as a here-string (`grep -q … <<< "$OUT"`); where
  the producer's own exit status mattered, check it apart. `scripts/test-toolchain-check.sh` binds it.
- **A harness never finds a process by a name another process can carry** (slice-114): `pgrep -f '^sleep 30$'` matched a
  session's own polling loop beside the verify run and read it as a server left behind — three verify rounds red,
  thirteen standalone runs green. Give the process an argument unique to the run (`sleep 30.$$`) and match that.

## Tabus (Anti-Patterns)

- No short-name command shim files.
- No silent correction of Rules ↔ State drift — report, let the human decide.
- **A rule is never described twice.** When a command's interactive and Subagent-Mode paths
  share a rule, one of them defines it and the other **delegates** to it with a
  `<!-- craft:delegates -->` token. Two descriptions of one contract, with only one of them
  maintained, is how the Phase-7 routing bug (B1, slice-031) came about and survived — the
  subagent path handled the drop, the interactive one did not. Adding checks *on top of* a
  duplication does not make it safe; the second copy has to go.
  **Where a copy cannot go, it is *bound*.** A profile template and the docs page exist so a
  human reads the values where they are needed, so the copy stays and carries a marker, and a
  harness compares it against the one declaration in both directions, with a declared
  binding-site count per file. A bound copy is not an exception to this tabu but its other
  half — an *un*bound one is the violation (slice-046).
- No skipping git hooks or signing (`--no-verify`, `--no-gpg-sign`).

## Deployment

- **Branch model:** trunk-based — commits land directly on `main`.
- **Release tagging:** SemVer; `CHANGELOG.md` follows Keep a Changelog.
- **Versioning:** a major bump is reserved for a headline feature (autopilot ships as 2.0.0); an interim release
  bumps the minor even with breaking behavior changes, and then opens its CHANGELOG section with an upgrade note.
- **Release mechanics:** the `version` is Claude Code's update key — bump it for every release; the marketplace
  installs `main`'s HEAD, so the push is the release; tag the pushed commit (`git tag -a vX.Y.Z origin/main`);
  write each CHANGELOG item on one line (a GitHub release body turns single newlines into hard breaks) and
  generate the release notes from that section.
- **Distribution:** a single GitHub repo hosts both the marketplace and the plugin;
  `/craft:upgrade` syncs the marketplace clone.
- **Pre-release check:** `claude plugin validate .`.

## Worktree Settings (optional)

- **Worktree path pattern:** `../<repo>-worktrees/<slice-id>-<slug>/` (default)
- **Branch name pattern:** `<slice-id>-<slug>` (default)

> Worktrees live outside the project root, so `/craft:execute` adds their shared
> base directory to `permissions.additionalDirectories` in
> `.claude/settings.local.json` on first run — once, after a confirmation — to
> avoid per-path permission prompts. Idempotent; existing permissions are merged,
> never overwritten; `.gitignore` is left to `/craft:onboard` and `/craft:prime` step 4f.

## Read-Only Context Sources (optional)

> Reference material the agent may **read** but never **write**. A PreToolUse guard
> (`readonly-context-guard.sh`) denies Write/Edit/NotebookEdit targeting any path below.
> The in-repo `research/` folder is always protected by convention — no entry needed.
> Declare external "connected projects" as `- <absolute-path>` bullets; each is added
> read-only to `permissions.additionalDirectories` (idempotent; `.gitignore` is left to `/craft:onboard` and `/craft:prime` step 4f) so it stays
> readable but write-blocked.

(no connected projects declared)

## Secret Files (optional)

> No CRAFT agent reads a secret. A PreToolUse guard (`secrets-guard.sh`) denies a Read, Grep,
> Bash or MCP tool call that would put a secret file's content into the context — its built-in
> defaults cover e.g. `.env*`, private keys, `*.pem` / `*.key`, `auth.json`, `.netrc` and a
> token-holding `.npmrc`, in every project, with or without this section (the full list:
> `bash <plugin-root>/hooks/secrets-guard.sh --defaults`). Here a project adds its own secret
> files as `- <pattern>` bullets and exempts a file that holds no secret as `- !<pattern>`. A
> pattern without `/` matches a file name at any depth; with `/`, the path from the project root
> (in every worktree of the repository too). An exception frees files inside this project only —
> never one outside it, never a `~/` path. Exceptions are the human's decision — an agent never
> adds one.

(no project-specific secret files declared)

## Dev Access (optional)

> Credentials of a local, development, staging or test system the agent may read and use — never a
> live one (F14). Each dev file is named here as a `- <path>` bullet, relative to the project root;
> it must be gitignored and untracked, and its first line declares its environment and hosts:
> `# craft:dev-access environment=staging hosts=staging.example.test,localhost:8000`, then
> `KEY=value` lines whose URLs and host values (keys ending in HOST, SERVER, DOMAIN …) stay within
> those hosts. A `- Production-Hosts: <host>, …` line is the tripwire and required (`*` wildcards;
> `- Production-Hosts: none` when no live system exists): a dev file naming one is denied, and
> without it — or with a production line that cannot be read — dev access is off. A commented-out
> `KEY=value` is checked like a value; a URL in a prose comment only against Production-Hosts. Write
> a declaration as a path in backticks; a prose line starting with Production or Live holds no
> colon. A Read of a dev file that passes every check asks the human (a permission prompt) — no rule
> or mode answers it for them; headless and in the autopilot it is a deny. With `remember=always` in
> its header it asks once, until the content changes — that one approval then covers later sessions,
> subagents and headless or autopilot runs too. Every other access stays denied. Declarations are
> the human's — an agent never adds one; `/craft:onboard` and `/craft:prime` write one only from the
> human's answers.

(no dev access declared)

## Self-Verification Settings (optional)

- **Max attempts:** 5
- **Auto-trigger threshold:** 2
- **Token brake during loop:** 15000
- **Stale slice threshold:** 7 days
