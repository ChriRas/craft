# CRAFT

CRAFT is a Claude Code plugin — *Coding with Rules, Autonomy, Feedback, Tests*. This
repository is the plugin's own source, and it dogfoods CRAFT: its development runs
through the CRAFT workflow.

## Project Knowledge

- [`.claude/project/intent.md`](./.claude/project/intent.md) — Vision, goals, architectural decisions.
- [`.claude/project/rules.md`](./.claude/project/rules.md) — Stack, conventions, deployment, tabus.
- [`.claude/project/slices/`](./.claude/project/slices/) — Archived completed slices (Decision Log).

## Design Records

- [`brainstorm-decisions.md`](./brainstorm-decisions.md) — the full decision log (D1–D44).
- [`plugin-architecture.md`](./plugin-architecture.md) — the build blueprint.
- [`README.md`](./README.md) — plugin overview and command reference.
- [`CONTRIBUTING.md`](./CONTRIBUTING.md) ([deutsch](./CONTRIBUTING.de.md)) — developer workflow: `--plugin-dir`, harnesses, conventions, release mechanics.

## Active Work

- [`.claude/plans/`](./.claude/plans/) — currently active slice plans (ephemeral; deleted on Phase 8 cleanup).

## Common Commands

```bash
# Validate the plugin manifest + asset structure
claude plugin validate .

# Read-only context guard + sync helper — self-contained Bash harness. It also
# asserts that the guard's normalize_path and the helper's os.path.normpath agree,
# which is the only thing keeping the two implementations from drifting. It also asserts that this
# helper and scripts/ensure-worktree-trust.sh take the settings file's GITIGNORED= verdict from
# scripts/ensure-gitignore.sh and never write .gitignore themselves; the verdict covers the repository-root
# .claude/settings.local.json (the file they write), also in a project that sits in a subdirectory of its
# repository, and execute.md's GITIGNORED=no line is pinned to name that file. Keep green.
bash scripts/test-readonly-context.sh

# Workflow phase-transition graph — the Status graph declared in skills/workflow/SKILL.md
# (## Phase Transition Rules) must stay closed under both Phase-7 configurations, the
# commands' <!-- craft:writes --> / <!-- craft:reads --> markers must match the table in
# BOTH directions, and /craft:continue must route each status to the graph's consumer.
# The markers are the contract — prose is deliberately NOT checked, because a grep cannot
# tell a prescription from a prohibition. Mark any new Status write, or the graph goes
# blind. A lean command's references/<command>.md (epic-008) is read as part of that command — its markers moved
# there with their sentences. Run after touching any command's Status handling. Keep green.
bash scripts/test-workflow-status-graph.sh

# Docs-site consistency — docs/index.html (the bilingual GitHub Pages site) must stay
# in sync with the plugin surface: version badge == plugin.json, asset counts ==
# directory listings, EN/DE parity, anchors, tag balance. This is the staleness
# detector for the published docs. The editorial contract and regeneration guide live
# in .claude/skills/docs-site/SKILL.md. Run after touching docs/ or any plugin asset.
# Keep green.
bash scripts/test-docs-site.sh

# Plugin cache drift helper — scripts/check-plugin-cache-drift.sh decides whether the
# running plugin (the installed cache copy) matches this working tree, by content: the
# version cannot tell, it stays the same while the repo changes. /craft:prime step 5c
# reports it. Covers in-sync / diverged (modified, added, removed) / not-dev-repo /
# unknown, and that docs-only or gitignored edits raise no false alarm. Keep green.
bash scripts/test-plugin-cache-drift.sh

# Toolchain check — scripts/check-toolchain.sh reports bash (>= 5.0, one constant) and python3
# with an OS-aware install command (brew / apt / dnf / yum / pacman / apk / zypper / Windows), and
# compares the bash the SessionStart hook recorded in .claude/plans/.hook-env. It also reports agent-browser against its
# minimum version (one constant beside the source and the install / upgrade commands; too old or unreadable only warns,
# never aborts — slice-111); README and the docs site carry bound copies of those values, checked here against real
# helper runs. /craft:prime runs
# it in pre-flight. The harness drives every platform via test-only overrides and runs the hook
# under /bin/bash (3.2 on macOS) — hooks/, this helper, the handoff-marker helper the hook calls and the
# review-findings parser that helper calls must stay bash-3.2-compatible. It also pins prime's hook-bash line
# (informational `·`, never `⚠`) and the status-graph harness's guard (stops only for a too-old bash, never for
# a missing python3), and binds every hooks/hooks.json command hook to `bash "${CLAUDE_PLUGIN_ROOT}/hooks/<name>.sh"`
# — quoted (B38: unquoted, a plugin path with a space split the command and no hook started) and never the exec form
# (`args`: an older Claude Code may drop it and run a bare bash on the hook payload, review R1-1) — with every
# hooks/*.sh registered exactly once and mutated copies that must go red. It also lints every scripts/test-*.sh for a
# pipe into an early-exiting grep (`| grep -q` / `-l` / `-m`): under pipefail the producer gets SIGPIPE and the check
# flakes red (B46, slice-109; rules.md → Code Conventions) — the premise shown, the scanner self-tested. Keep green.
bash scripts/test-toolchain-check.sh

# Local-state gitignore helper — scripts/ensure-gitignore.sh decides, via git check-ignore, whether
# the project's own .gitignore files cover CRAFT's local state (.primed, .hook-env, .execute.lock,
# .closed/, settings.local.json, .craft/) and appends the missing paths to one "# CRAFT local state" block.
# /craft:onboard applies it, /craft:prime step 4f offers it. Covers broader rules, a project negation
# (reads negated, never appended — a negated directory is the pinned known limit), global excludes
# (never coverage), idempotency, conflict restore, and a /bin/bash 3.2 run. Keep green.
bash scripts/test-gitignore-sync.sh

# Handoff marker lifecycle — scripts/handoff-marker-state.sh decides whether a worktree's
# .craft/handoff.md is still live: the slice plan in that worktree is the truth, and each marker status
# pairs with one plan status and, through the marker's Episode:, with one episode of it — the plan's
# Paused-since / Blocked-since stamp or its review round (tables in skills/workflow/SKILL.md; the harness
# fails when they disagree), so a re-entered status never revives an old marker. The SessionStart hook,
# /craft:worktree-status, /craft:execute and slice-builder count only LIVE markers; slice-builder renames a
# stale one; /craft:continue's resume moves a plan off paused. Covers the full pairing matrix, the episode
# matrix (resume, a later pause, a later block, a new review round, malformed episodes, legacy markers), doubt-means-live, --resolve/--retry,
# the hook's fail-open path, the pinned writer and reader sets (every writer names Episode: and the pause
# record; /craft:abort and /craft:worktree-clean show a live marker before removal) and /bin/bash 3.2 runs.
# Keep green.
bash scripts/test-handoff-marker-state.sh

# Review findings record — scripts/review-findings-state.sh is the one parser of a slice plan's
# ## Review Findings: rounds, finding IDs (R<round>-<n>), the resolution (the last ' · ' field) and
# which lines are open. /craft:review Steps 6/7 and its Subagent-Mode gate, /craft:commit Step 5
# (follow-ups) and scripts/handoff-marker-state.sh (a review episode, B11) call it. It also derives the ping-pong
# breaker (slice-052) — TRIP= / REOPEN= / ROUND_CAP= (a `- note · extra round granted` line raises the cap) — which
# /craft:review Pre-flight step 4 (the round cap) and Step 9 (the autopilot breaker) read; nothing stores a counter.
# Covers legacy records, every resolution value (incl. accepted → known limit, archived via --followups), the quoted-value
# false positive, malformed-means-open, advisory rounds, --followups, the Step-6 agreement, the breaker (first reopen of a
# looped-back line, round cap, answered reopens, doubt, grants) and bash 3.2. Keep green.
bash scripts/test-review-findings-state.sh

# Execute re-run state — scripts/execute-resume-state.sh decides what a /craft:execute re-run finds per
# slice: create, reuse (an existing worktree), skip (merged by a merge commit, or archived), resume (the
# sequential slice an earlier run left open), held (paused/blocked) or conflict (a leftover branch,
# worktree or path, a dirty tree or wrong branch nothing accounts for). /craft:execute step 1c calls it
# before anything is created. Covers real git fixtures, the ancestor trap, both landings, an autopilot run's
# epic branch passed as the trunk (slice-049 — no helper change, the sequential rows answer it), and that
# commands/execute.md handles every ACTION value. Since slice-067 (B15) the plan guard `plan_not_committed` is
# epic-line only: a slice's plan is handed into its worktree (plan-roundtrip.sh, below), so a slice whose plan is
# untracked, ignored or edited since its commit reads `create`. Also covers scripts/tree-dirt-state.sh: CRAFT's plans,
# counters and local state are no dirt for /craft:execute A3, /craft:commit and the re-run, and those
# commands judge the tree only through it. Since slice-066 (B20) it also runs `git worktree remove` for real on an
# epic worktree holding step 9's checkpoint record: the record, kept as state and self-ignored through its nested
# .craft/.gitignore (also under a project's `!.craft/` negation), lets the removal succeed, while a bare record
# still blocks it and any other file under .craft/ still is dirt; execute.md step 9 is pinned to those two lines.
# Its `--scope slice-worktree` (slice-067) also counts neither `.craft/` nor any local-state path of that list at the
# worktree root (the seeded `.claude/plans/.primed`, a session's `.hook-env`) — in a subdirectory project too — and is
# what /craft:execute step 6 commits from. Keep green.
bash scripts/test-execute-resume-state.sh

# Plan round trip — scripts/plan-roundtrip.sh (slice-067, B15) is parallel worktree mode's plan hand-in (`in`, step 5),
# read-back (`back`, step 6, only at `committing`, after step 6 committed the slice's work on its branch) and release
# (`release`, /craft:commit Step 7, before `git worktree remove`). A record in <worktree>/.craft/plan-roundtrip keeps any
# copy nobody read from being overwritten (a conflict, never a write) and hides itself through <worktree>/.craft/.gitignore
# (the pattern of slice-066's checkpoint record); no removal command lives in the helper (D34). Covers real worktree
# fixtures from the hand-in to a landed `git merge --no-ff` and a removed worktree — in a root project with the CRAFT
# block, one without a `.craft/` ignore, one without any .gitignore and a subdirectory project with and without the
# block, the last three after a planted Phase-5 handoff (a resolved marker and `.hook-env` at the worktree root, which
# `release` hides; on a conflict it hides nothing) — the premise cases (a bare record, a bare `.closed/` copy, a bare
# `.primed` seed and a resolved marker each block `git worktree remove`), the hand-in on a reused worktree without a
# record, and the pinned sites in execute.md, commit.md and slice-builder.md. Keep green.
bash scripts/test-plan-roundtrip.sh

# Tracked plan landing — scripts/plan-landing.sh takes a tracked slice plan off the trunk under
# pull-request + Protected-main: `close` commits the plan's removal on the PR branch (by pathspec — a
# `git rm --cached` + pathspec commit would re-track it) and `sync` drops the local plan copy before it
# checks out and fast-forwards the merged trunk, putting the copy back when that fails. /craft:commit
# Step 6 (first pass) and Step 7 (second pass) call it. Covers a bare-origin fixture with a simulated
# merge, R1-2/R2-6 of slice-039, the rollback paths, a fresh clone reading the slice as landed, and
# that commands/commit.md calls both. Keep green.
bash scripts/test-plan-landing.sh

# Epic entry link — scripts/epic-entry-link.sh defines an epic's decomposition entry format once and links
# an entry to its slice-ID: /craft:plan offers `candidates` and runs `link` after it allocates the ID, and
# /craft:execute A6 resolves entries only through `resolve` (plan | landed | missing | ambiguous | unlinked),
# so an epic re-run still finds a slice whose plan is gone. Covers idempotent links, a live ID never overwritten
# while a dead one (aborted slice) is relinked, target IDs that do not exist or sit in another epic, ambiguous /
# missing entries, CRLF / indented and nested fences / ignored list items / the section boundary, byte-exact
# in-place writes that never report a failed write as success, a landed slice read as archived by
# execute-resume-state fed from `resolve`, and that plan.md / execute.md (every state) / epic.md / the epic
# template use it. Keep green.
bash scripts/test-epic-entry-link.sh

# Example regions — scripts/example-regions.sh is the ONE answer to "is this line an example
# rather than content?", shared by every parser of the plan files (epic-entry-link.sh, review-findings-state.sh,
# verify-run.sh, visual-measure.sh, visual-findings-state.sh, usage-state.sh, autopilot-log.sh, autopilot-briefing.sh, epic-close-state.sh, flow-state.sh,
# epic-digest.sh, plan-gate-state.sh, demo-steps-state.sh, prime-report.sh, knowledge-index.sh, reference-section.sh) and by test-workflow-status-graph.sh, test-model-enum.sh and
# test-choice-prompts.sh. Four scripts used to decide it separately
# with naive parity toggles and demonstrably disagreed. It PARSES the constructs instead of
# counting them: fenced blocks (nested, indented, blockquoted, unclosed), multi-line HTML comment
# blocks, and <pre> in the one binding site that is not Markdown (docs/index.html). The CALLER
# passes the mode; the helper takes it as an argument and exits 2 without one. A SINGLE-LINE HTML comment is never an example, because CRAFT's markers ARE HTML comments.
# `blank` keeps the line count so callers keep their line numbers; `report` names an unclosed
# fence, which is how a harness learns it is checking fewer things than it thinks. bash 3.2 and no
# python3, because review-findings-state.sh reaches it from the SessionStart hook and that path
# must not gain a dependency that can be missing; a consumer without the helper FAILS rather than
# answering. The case table is the contract and was written before the helper existed. Keep green.
bash scripts/test-example-regions.sh

# Model enum + capability tiers — the allowed model values are DECLARED once, in model-defaults.md
# under a `craft:model-enum canonical` marker, and every other site that names them carries the same
# marker and is compared against that declaration in both directions, with an expected binding-site count per file, and a tree-wide scan
# so a marked file missing from that list fails instead of going unchecked. This comment names no
# values on purpose, and the harness carries no copy of the value LIST — its self-test fixtures are
# built from the canonical line at run time, so adding a value to the FRONTMATTER enum is an edit to
# the eight marked lines a human reads (in seven files) and nothing else; adding a SPAWN-REACHABLE
# value is that line plus SPAWN_EXPECTED_VALUES in the harness, which fails loudly and says so. (Two fixtures do name a single agent model; the
# harness header says so.) A list in either place would be exactly the unbound copy the mechanism exists to prevent. The copies in the templates and the docs page cannot
# be removed — they exist so a human reads the values where they are — so they are bound instead. It also pins the two rules that keep
# `fable` human-chosen (no shipped agent declares it) and the agent frontmatter honest against
# model-defaults.md → Cache TTL (1h for an agent that waits, the 5m default for a short-burst one —
# code-reviewer's BARE frontmatter is asserted, so it reads as a decision, not an oversight), and it
# binds EVERY agent in agents/ to BOTH tables that describe its model — the cross-check loops over
# the directory, so a third agent is covered the moment it exists and fails the run until its tier
# row exists; the edits adding one are listed in model-defaults.md → Resolution Order, which also
# says which of them still fail quietly. KNOWN LIMITS: described ONCE, in
# model-defaults.md → How a copy is bound → Known limits of the binding mechanism. slice-047 closed
# the ten holes that block used to list (fences nested/unbalanced/tilde/blockquoted, an HTML comment
# block, a <pre> in the docs page, the raw table reads, the hardcoded tier set, the ambiguous
# self-test mutation); TWO remain there, and neither is a fence problem. Do not restate them here —
# this block is a pointer on purpose. 57 mutation fixtures that must go red,
# 3 legitimate edits that must stay green, and a positive control prove the checks bite. Read those
# numbers off a run (`| grep -c "correctly RED"`), never re-derive them — they were wrong in four
# places at once in round 8 because each surface was updated by hand at a different time. It also binds a
# SECOND declaration, model-defaults.md → Spawn-Reachable Values: the values a spawn parameter can carry,
# which three commands read at run time — bound by a declared value count, a subset relation to the enum,
# and a presence check on the rule and its heading. Keep green.
bash scripts/test-model-enum.sh

# Delete-safe closing — B19 / D34: CRAFT never goes around a user rule that denies or asks on removing
# files. scripts/delete-mode.sh decides, on the concrete `rm -- <path>` the agent would issue and over every
# settings level a script can read, whether such a rule applies (doubt means move); scripts/close-file.sh
# then moves the file into the gitignored .claude/plans/.closed/ or prints DELETE_CMD for the agent — it never
# removes anything itself; scripts/execute-lock.sh keeps the /craft:execute lock as state (held / released,
# owner = CLAUDE_PID + start time) with one fixed takeover rule. Covers the rule matrix, move / collision /
# refusal cases, every lock state incl. legacy locks, the guard's read block on .closed/ under bash 5 and
# /bin/bash 3.2, that no scanner sees .closed/, the pinned close sites (commit.md, abort.md) with no
# agent-issued rm left in the prose, and prime's cleanup hint (run for real on a fixture). Since slice-066 (B20) it
# also pins that execute.md step 9 keeps the checkpoint record as state — no removal of its lines, the file or .craft/.
# Keep green.
bash scripts/test-delete-safe.sh

# Autopilot verification — D35: inside an autopilot run, Phase 5 is verified by command, not by the builder's report.
# scripts/verify-run.sh parses a slice plan's <!-- craft:verify --> block (a single-line marker inside ## Test
# Strategy, never a fence — example-regions.sh decides what is an example), judges EVERY check command against the
# user's deny / ask rules before anything runs (scripts/permission-rule-match.sh — the one matcher, shared with
# delete-mode.sh, subcommand-aware like Claude Code: compound commands, substitutions, wrappers — `exec` too since
# slice-116 —, assignments), runs
# the checks with a timeout and appends the evidence round to the plan itself. Covers pass / fail / none / malformed /
# refused (a subcommand rule, an ask rule, every settings level, doubt — and that nothing ran), timeouts, append-only
# rounds, `--only` (a named subset — the autopilot debug loop's verdict, slice-053; its round never reads as a Phase-5
# pass) and the no-python3 path. Keep green.
bash scripts/test-verify-run.sh

# Autopilot plan gate — scripts/plan-gate-state.sh decides which slice plans of an epic still await the autopilot's
# plan gate (slice-054): a plan a slice-planner wrote carries `> Planned-by:` in its frontmatter, and it awaits until
# a `plan gate approved: <ids>` line in the epic plan's ## Autopilot Log names it — derived, never stored. Covers
# hand-planned epics (no gate), partial and foreign-epic approvals, malformed approval lines (approve nothing), lines
# outside the log or in a fence, CRLF, NEEDS-HUMAN: counting (bold, checkbox, numbered forms too), ORPHAN plans — active
# plans no entry of any epic links, which /craft:execute → ap asks about before planning — and pins that execute.md /
# plan.md / the agent use it. Since slice-055 it also parses the epic plan's ## Plan Review (the plan-architect's rounds):
# open findings, malformed lines (counted open, autonomy 0) and the autonomous revision rounds left per planning pass.
# Since slice-118 also DEMO_OPEN per plan and DEMO_OPEN_COUNT over awaiting plans (demo-steps-state.sh's OPEN=, kept apart
# from NEEDS_HUMAN; the helper missing counts 1) and the ap-gate's [Y] withheld on it. Keep green.
bash scripts/test-plan-gate-state.sh

# Autopilot epic-end digest — scripts/epic-digest.sh prints the whole "Autopilot — epic complete" block that
# /craft:execute a5 relays unchanged (slice-057, B22): per slice the first sentence of ## What, its follow-ups and its
# Phase-7 candidates (matched at the line start), then the epic plan's ## UX Demo Script byte-equal. The master wrote
# this block from memory before (slice-056 probes 3 and 4). Covers the exact block, the demo script byte-equal, CRLF,
# first-sentence rules, fenced decoys, and named errors that print nothing on stdout (a slice not landed, an archive
# missing or doubled, no ## What, no demo script). Since slice-117 also one `visual:` line per slice (its demo block's
# `- Visual check:` line) and, for an epic plan with a visual block, one `epic check:` line from
# visual-findings-state.sh gate (closed without a branch, open on a fresh passing check). Keep green.
bash scripts/test-epic-digest.sh

# Autopilot budget guard — scripts/usage-state.sh is the one judge of whether the plan's usage windows allow an autopilot
# run to start a slice (before), go on within one (during, the slice-builder at every boundary of its spawn) or go on after one
# (after); the master and the builder act on VERDICT= only (slice-058, design record §6). Its input is the tap
# scripts/statusline-tap.sh (POSIX sh, wired by the user into statusLine) writes; limits come from craft-profile.md →
# ## Autopilot, the forecast is derived from the Δ five_hour fields of the epic's ## Autopilot Log. Covers missing / stale /
# malformed taps (conservative mode), the last reading the tap keeps when a session without rate_limits replaces it and
# the estimated mode that judges it against Budget-estimated (slice-093), every limit at its edge, the fixed overage heuristic, profile overrides and invalid
# values, forecast samples (fenced, CRLF, another section), the per-slice delta (reset, resume, negative), the tap's
# byte-equal pass-through and fail-open path, the pinned call sites in execute.md / build.md / slice-builder / prime.md and
# the profile copies bound to the helper's DEFAULTS. Keep green.
bash scripts/test-usage-state.sh

# Statusline tap wiring — scripts/ensure-statusline-tap.sh (slice-059, D36) wires the usage tap the budget guard reads into
# the USER's statusLine, only on a yes: /craft:prime step 4h and /craft:onboard offer --apply; --remove takes it out again.
# The marketplace clone is found through known_marketplaces.json and never wired while its tap does not exist; a project /
# local / managed statusLine wins and is only reported. Covers every --check state (absent, misrouted working tree / cache,
# no-refresh, overridden at each level, tap-missing, unrecognized) and that --check never writes, --apply for plain and
# compound commands (sh -c wrap), re-routes, key / indent / symlink / mode preservation, idempotency and the byte-equal
# backup, refusals that write nothing, the --apply → --remove round trip, the written command actually executed against
# the original, a foreign script that carries the tap's name (BUG-1), the clone chosen among several marketplaces, hidden
# and double taps, a failed write (exit 7), and the pinned prime / onboard sites. Keep green.
bash scripts/test-statusline-wiring.sh

# Autopilot cache guard — slice-060 (design record §7): while an autopilot session waits on the human, the UserPromptSubmit
# hook hooks/cache-guard.sh blocks a prompt that arrives after the prompt cache expired (no request is sent) and names the
# restart (/clear, then /craft:execute <epic> --autopilot); scripts/cache-guard-marker.sh arms / disarms it per session and
# states the expiry line every human stop prints. Covers block / pass for every fixture (marker armed / absent / disarmed /
# another session, tap warm / cold / missing / stale / another session, tokens below / at / above the threshold, profile
# override and invalid values, hand-back and task-notification prompts, /clear, malformed payload / marker / tap, no
# python3) under BOTH the running bash and a real /bin/bash 3.2 (any stderr text fails), the helper's round trip with the
# hook, the profile key's warning, the copies bound to usage-state.sh / statusline-tap.sh (tap path, default threshold,
# stale age), the hooks.json registration, and the sites in /craft:execute (router + references/execute.md) that arm and disarm (markers). Keep green.
bash scripts/test-cache-guard.sh

# Epic close — scripts/epic-close-state.sh (slice-061 / 062 / 068, B24 / B26 / B25, D37 / D38 / D39) decides whether
# /craft:commit's Epic-close mode can close an epic now. KIND=autopilot: its ## Autopilot Log's last ■ line is a5's
# `merged into <trunk>`, or `PR #<N> opened` once the trunk holds that PR's merge (pr-path until then — the close rides on
# the open PR; a plan at `Status: awaiting-approval` reads `closing`, its close PR open);
# KIND=sequential (no autopilot log — a sequential run or a hand-worked epic): no a5 answer needed. Both: every
# decomposition entry landed (epic-entry-link.sh resolve), and an epic branch, if any, is merged — a merge commit on the
# trunk with the branch tip as a non-first parent (the ancestor trap: a branch without own commits is no merge), or, an
# autopilot branch gone, a5's merge subject or GitHub's `Merge pull request #<N> from …` subject. Covers real git fixtures for every STATE (closable, not-signed-off incl.
# run_stopped, not-merged incl. another trunk, pr-path, closing, entries-open, branch-unmerged, malformed) in both kinds, the last
# answer winning, ■ lines in a fence / outside the log / of another epic, CRLF, scan mode, errors, that it writes nothing,
# the epic archive template (templates/epic-archive.md.template: its sections and frontmatter keys, no ## Commits), and the
# pinned sites in commands/commit.md (the template in Step 5, Epic-close and P3; since slice-068 the PR path's two passes —
# plan-landing.sh close / sync, the close branch and gh pr create — and no stale "close it by hand (B25)") and execute.md a5
# and s5 — and that no shipped file still names the mode by its slice-061 name. Keep green.
bash scripts/test-epic-close-state.sh

# Autopilot log — scripts/autopilot-log.sh (slice-063, B23) writes every line of an epic plan's ## Autopilot Log: it reads
# the clock itself (the master stamped invented times twice — slice-049, slice-057 probe 1), places the line as the
# section's last (a missing section above ## Recap Draft, CRLF, fenced decoys), checks it landed and prints it for the
# master to relay. Its gate holds a1: a slice step (▶ / ✓ with a slice-ID, ap's `planned from entry` aside) is refused
# until this invocation logged `run started` at or after the execute lock's SINCE= (slice-056 probe 3 re-ran without
# the briefing). Also pins execute.md: no hand-written log line or datetime command, the gate's route back to a1, and
# .craft/tmp/ as the master's only place for its own files. (--slices-from, the a4 re-run's slice list read off the epic
# plan, is covered in test-execute-resume-state.sh.) Keep green.
bash scripts/test-autopilot-log.sh

# Autopilot run-start briefing — scripts/autopilot-briefing.sh (slice-069, B27) prints the whole "Autopilot — briefing" block
# that /craft:execute a1 and the plan gate only relay unchanged, the way epic-digest.sh does for a5 (slice-063's probe: the a1
# block was printed, but not bound): title, branch, occupied checkout, the slice order, the "Stops for you at" lines and the
# Esc / resume line. It never decides a slice's state — execute-resume-state.sh does; the order puts a resume slice first, then
# the open slices topologically by Depends-On, ties in decomposition order (s1 states the same tie-break). Covers real git
# fixtures for the exact block, reordering, a landed dependency, [landed: …], resume / held marks, the Stops text byte-equal,
# the title with and without " — ", CRLF, example regions, every ERROR= with an empty stdout (usage, an unreadable plan,
# missing frontmatter, a missing helper or python3, RESULT=conflict, a Depends-On cycle), read-only, and the pins on
# /craft:execute (router + references/execute.md: a1 runs the helper and relays unchanged, the ⛔ stop, ap step 5's ⚠ line, s1's tie-break, no
# "Stops for you at:" line left in execute.md). Keep green.
bash scripts/test-autopilot-briefing.sh

# Auto slice flow — D42 / slice-074: with `## Slice Flow` -> `Mode: auto` (the default; `careful` ships `manual`) an interactive slice
# moves from phase to phase by itself, up to and including the commit. scripts/flow-state.sh is the one judge: at the end of a phase
# command the agent asks it (mode from the profile, the plan's Status, `--from`: one value per command, skills/workflow/SKILL.md -> Auto flow) and acts on NEXT= /
# STOP= only — doubt means stop. Covers every status x both modes, the default without a profile / block / key, invalid values, the
# block boundary (`Execution -> Mode` is not read), CRLF, a missing or malformed plan, --from, --mode, --map, and the pins: the rule once
# in skills/workflow/SKILL.md, the `craft:flow` marker in the phase commands and plan.md, prime / onboard / template / presets / defaults.
# The helper's status -> command map (`--map`) is bound to the declared phase graph by test-workflow-status-graph.sh (FLOW) in both
# directions. Keep green.
bash scripts/test-flow-state.sh

# Pause request — D42 / slice-075, both flow modes since slice-077: the human pauses a slice in flight by sending a message that is only `pause`, `pausieren` or
# `/craft:pause` (the last is a command: Claude Code holds it until the turn ends, so it takes effect only then). The UserPromptSubmit hook hooks/pause-watch.sh (bash 3.2, fail-open, silent: it never prints and never blocks) and the
# agent itself (scripts/pause-request.sh request) record it in .claude/plans/.pause-request, kept as state and never removed; flow-state.sh
# asks `pause-request.sh state --plan` (this session, live, not older than the plan's `> Resumed:`) and prints STOP=pause-requested at the
# next sub-task or phase boundary; /craft:pause and /craft:handoff consume it. Covers the word matrix (a sentence with the word, stop,
# halt, empty: none), a malformed / missing payload and an unwritable marker (the prompt passes, no stderr), both modes record / no slice in
# flight, flow-state's STOP=pause-requested under manual and invalid-mode (only for a plan in flight), the marker round trip, the foreign-session / consumed / malformed / pre-resume cases, every hook case under the running bash
# AND a real /bin/bash 3.2, the hooks.json registration and the sites of the rule. It also binds the marked pause-word sentence
# (`<!-- craft:pause-word -->`: pause-request.sh request, finish the running step, /craft:handoff, /craft:pause, in that order) at six
# declared sites in both directions, and commands/pause.md (its exits that pause nothing run Step 3, the handoff bullet, the
# prompt-of-its-own line, rule 3's pointer) - twelve mutation fixtures go red. THE FINDING (re-test T3): UserPromptSubmit did not fire
# for a message delivered mid-turn, so the hook covers only a pause word sent as a prompt of its own; what the agent does on seeing a
# word is NOT shown by this harness - the interactive re-test is. Keep green.
bash scripts/test-pause-watch.sh

# Choice-prompt sites — D40 amended / slice-076: every human-choice site in commands/*.md, references/*.md (not references/workflow.md, where the
# convention itself is written) and skills/debug/SKILL.md names
# `AskUserQuestion` itself, on one line marked `<!-- craft:choice -->`, because human test T2 showed that a pointer to
# skills/workflow/SKILL.md -> Choice prompts is never followed. scripts/test-choice-prompts.sh binds the sentences: the tool name
# on the marker's line, a `<!-- craft:choice sequence -->` marker (slice-077: a question that depends on an earlier answer is asked in an
# `AskUserQuestion` call of its own - the fixed phrase on the line, a declared SEQUENCES count), a `<!-- craft:choice content -->`
# marker (slice-098: where the human judges content - a recap paragraph, a commit split, a decision, a finding, a diff - that
# content goes into the question text, because an open dialog hides what was printed before it; the phrase `the content in the
# question text` on the line, a declared CONTENTS count), a `<!-- craft:choice typed -->` marker only in commands/execute.md or references/execute.md and in the block of a cache-guard arm
# marker (the guard's stops stay typed), a declared site count per file (read off the run) compared in both directions, and a
# legend scan (two or more bracketed capitals, `(Y / ...)` or a vertical one-letter-per-line menu must lie within a window below a marker; a legend that is not
# asked carries `<!-- craft:choice none -->`). Mutation self-tests on copies (tool name removed, marker removed, the sequence phrase removed, a sequence marker turned plain, a SEQUENCES count changed, the content phrase removed, a
# content marker turned plain, a CONTENTS count changed, unmarked legend,
# typed marker moved out of its arm block, tool name on a typed marker, a count changed) go red; the unchanged tree and a
# negated mention stay green. Known limit: an open question with no legend and no marker is caught only by the count. Keep green.
bash scripts/test-choice-prompts.sh

# Worktree kinds — scripts/worktree-kinds.sh (slice-078, B33) decides which linked worktrees are CRAFT's: a branch carrying a
# `slice-<NNN>` or `epic-<NNN>` token (custom branch patterns included); a detached worktree or a foreign branch is not and
# decides nothing. /craft:commit's Mode Detection steps 0, 1 and 2 and /craft:execute's P5–P7 read its CRAFT_COUNT= instead
# of "only the main worktree" (a stray detached worktree kept epic-005 out of Epic-close and switched A6 off).
# A6 reads the mode steps 1–2 detected, never a worktree count, and step 2 names each CRAFT worktree that is no finalize
# target (slice-079: a slice still building elsewhere let a Standard commit land on a protected trunk); Step 7's
# In-place-finalize reads that mode and the start branch Mode Detection holds (slice-080: a worktree count skipped the
# merge while the plan was still closed) — pinned too.
# Covers real worktree fixtures (slice, epic, detached, foreign branch, custom pattern, token boundaries, prunable, a path
# with a space, a run from a linked worktree, errors), the pinned sites in commit.md / execute.md with no old predicate
# left (judged on the joined text — a wrapped phrase hid one site in round 1), and mutated copies that go red. Keep green.
bash scripts/test-worktree-kinds.sh

# Stack-pack contract — D43 / slice-083: the contract every skills/stack-*/ satisfies is defined once, in this harness's
# header — frontmatter (name = directory, a description, disable-model-invocation: true), the SKILL.md sections in order
# (Stack · Existing Projects · Reference Files · Build Order · Anti-Patterns · Sources), the listed references/ files in
# both directions, a size budget, no leftover {{…}} placeholder (a hidden file such as .DS_Store is no reference file),
# and ## Sources with an `As of` date and a basis (research: every source line an https URL). Since slice-092
# ## Existing Projects sits directly after ## Stack with at least one entry (how a pack recognises an existing project's
# older or alternative tools), and the Senior-Developer baseline carries exactly one line marked
# craft:existing-toolchain — the rule that a project's toolchain wins over a pack's default, stated there once. The
# template templates/stack-pack/ is a bound copy, checked against the same contract. It also checks /craft:onboard's detection
# table: every shipped pack has a row, the declared precedence pairs hold (a signal before the framework it builds on),
# stack-bash sits directly above `none`, which is last. Example regions are example-regions.sh's answer. Mutated copies
# (each in a directory of its own) go red, legitimate edits (an optional ## Provisioning, a second pack with its own row,
# a Finder .DS_Store) stay green, plus a positive control. Since slice-120 also C8: `references/ui.md` with a
# `<!-- craft:ui -->` declaration scripts/ui-paths-state.sh can read, dated and sourced. Keep green.
bash scripts/test-stack-packs.sh

# Prime report — scripts/prime-report.sh (slice-094, epic-007) runs /craft:prime's deterministic checks in one call
# (toolchain, plugin version, runtime drift, stack-pack, agent models, language, profile + autopilot budget + slice flow,
# read-only context, local-state gitignore, delete-safe, statusline tap, secret files / dev access — slice-108) and prints their status lines in prime's Output
# Format, SLOT= lines where the agent puts what only it can write (project, drift check, baseline), the active-slice
# section with the recommended next action (slice-095: phase labels bound to commands/status.md, both directions) and one
# ACTION= line (with DATA= lines) per question or abort. It writes nothing and carries no copy of another helper's values
# (the model values come from model-defaults.md at run time). Covers every status-line variant through stub helpers —
# ✓ / · / ⚠ / incomplete, every ACTION= line when due and never when not, the one abort listing every missing tool,
# every recommendation branch (handoff, stale, blocked co-firing, one / several / none, an open epic's next entry) —
# the whole green block byte-equal, read-only by checksum, mutated copies that go red, and a real run against this repo.
# Since slice-096 commands/prime.md (at most 4,500 bytes, pinned) runs it and relays the block; prime's rules and offers
# live in references/prime.md, one `<!-- craft:anchor <a> -->` section per ACTION anchor the script prints (both
# directions), and every SLOT= name is handled in prime.md — mutated copies of both files go red. Since slice-097 it also
# covers scripts/knowledge-index.sh, which /craft:prime and /craft:plan run instead of reading intent.md, rules.md and
# roadmap.md whole: the `##` headings with line numbers (example regions are no headings, ### is not indexed), rules.md's
# Tabus and Code Conventions in full while the output stays under 3,900 bytes (else their line range and a ⚠), a missing
# file or section, CRLF, /bin/bash 3.2, read-only, a real run against this repo, the pins on prime.md / plan.md and
# mutated copies that go red. Keep green.
bash scripts/test-prime-report.sh

# Reference sections — scripts/reference-section.sh (slice-099, epic-008) is the one reader of an anchored section of
# references/<command>.md: the heading directly below `<!-- craft:anchor <a> -->` up to the next heading of any level, the
# next anchor or the end of the file — the format is defined in its header once; example regions are example-regions.sh's
# answer. /craft:prime reads its ACTION sections through it, and so does every lean command of epic-008. Covers every
# boundary, anchors in a fence or a comment block (none), CRLF, every ERROR= reason, read-only and /bin/bash 3.2, then holds
# EVERY references/*.md to the format — anchors well-formed, unique, directly above a heading, each section at most 3,900
# bytes (context-mode's ~4 KB cut), no exemption — plus the pins on prime.md and test-prime-report.sh and mutated copies
# that go red. Since slice-100 a lean router (commands/review.md first, commands/commit.md since slice-101, commands/execute.md since slice-102, its autopilot path since slice-103, commands/onboard.md since slice-104, skills/workflow/SKILL.md since slice-105 — the workflow skill is the router of references/workflow.md) lists its sections under `## Sections` as
# "- `<anchor>` — …": the map must name every anchor of its reference and no other, and the router stays at or below the
# size ROUTER_MAX declares. Which anchors prime must have stays test-prime-report.sh's. Keep green.
bash scripts/test-reference-sections.sh

# Secrets guard — hooks/secrets-guard.sh (slice-106, F11) is the PreToolUse hook that keeps every CRAFT agent — the main
# session and each subagent — from reading a secret: it denies a Read, a Grep, a Bash or an MCP tool call that would put
# a secret file's bytes into the context (.env*, private keys, *.pem / *.key, auth.json, .netrc, a token-holding .npmrc …;
# a project adds patterns or exceptions under rules.md → ## Secret Files (optional), and an exception never frees a file
# outside the project or its worktrees), Bash environment dumps, recursive searches over a tree holding one (grep -r, rg,
# find -exec, xargs) and git commands that print a tracked one (judged by a --name-only re-run). It is registered as its own hooks.json entry with "onFailure": "block" (fail-closed) and,
# inside, doubt means deny. The harness feeds real PreToolUse events against a fixture project of real secret files, each
# carrying one canary, under the running bash and a real /bin/bash 3.2: every verdict, the canary in no output, the
# fail-closed paths (malformed event, no python3), dev access (F14, slice-107: a dev file rules.md → ## Dev Access declares
# is the one Read that asks the human instead of denying, when every check passes — header, test environment, gitignored and
# untracked, hosts, Production-Hosts; every failed check and every other route to it still denies; the prompt in the chat
# language; remember=always recorded by the PostToolUse hook hooks/dev-access-approve.sh after an approved Read, asked again on
# a changed file), and pins on the hooks.json entries (the recorder's too), the header's default lists and dev environments (template bound) and the
# marked rule sentence (`craft:secrets-rule`: canonical in the Senior-Developer baseline, one equal copy in each
# agents/*.md, nowhere else) — mutated copies go red. Since slice-115 agent-browser's saved sessions
# (~/.agent-browser/sessions/*, a namespace's state/sessions/*) are default secret patterns, and Bash stage 4 denies a
# direct agent-browser call that loads a session (--restore / --session-name / --state / --profile, the matching
# AGENT_BROWSER_* by assignment, env, export / declare -x or the hook's own environment, a config's restore / sessionName /
# state / profile key) or drives a `craft-` session (any case) or one it cannot know (`$S`) — the call found as any word of
# the segment (timeout, xargs, a loop's `do`, pnpm dlx …, review R1-1); the human's own named sessions stay free.
# Keep green.
bash scripts/test-secrets-guard.sh

# Secrets setup — scripts/secrets-setup.sh (slice-108, F15) writes the human's answers about project secret files and a
# dev / staging system into a project: /craft:prime step 4i asks when rules.md lacks `## Secret Files` or `## Dev Access`
# (detected by the missing section, never by a version), /craft:onboard asks too (also over the template's placeholder
# sections, which --apply replaces where they stand). It takes the section texts from templates/rules.md.template and the
# dev environments from the guard's --defaults — no copy — creates the dev file with its header line only (mode 600,
# gitignored by an in-repo rule, never overwritten; an existing one is never opened, its header is printed to paste) and
# probes the real guard. The harness runs fixture git repos end to end: --check (absent / placeholder / present, fences),
# --apply (placement, CRLF, a subdirectory project, .gitignore blocks, a global excludes rule not counting), a Read event
# against hooks/secrets-guard.sh answering `ask` (and `deny` once a value names a production host), real Bash events in
# which the guard passes the plain helper call naming an existing dev file or pattern and denies every other form (B1), every
# refusal writing nothing, mutated template / guard copies and a /bin/bash 3.2 run. Keep green.
bash scripts/test-secrets-setup.sh

# Secrets mask — hooks/secrets-mask.sh (slice-110, F13) is the PostToolUse hook, every tool, that masks what the guard
# cannot stop: a value from one of the project's secret files that a tool printed anyway (a test log, a stack trace)
# reaches the model as ‹masked:KEY›. It runs hooks/secrets-guard.sh --mask, so the guard stays the one definition of a
# secret file; a value is secret by a whole part of its key's name or by looking random (PEM lines, JWTs, a URL's
# userinfo and a bare value always; ${VAR} references, numbers, hosts and paths never), read per call and never stored;
# git lists the files (submodules and nested repositories too, with the guard's probe flags); a declared dev file that
# passes the guard's dev checks (F14) is left out; a missing or unreadable file holds no value, and in doubt (the time
# bound, an internal error) the output is withheld with its shape kept. The harness feeds real PostToolUse events in the tool_response shapes a headless probe
# captured (Bash, Read, Grep, MCP content blocks, a failed call's string) against fixtures of real secret files (nested,
# CRLF, multi-line and escaped quotes, a key inside .env, a bare value, in a git worktree, outside git), each value a
# canary: the output equals the input with exactly those values masked by key (PEM in any quoting, URL userinfo forms,
# an unclosed quote, padded base64, a project path pattern, a submodule, a nested repository); what stays (ordinary
# values — hosts, versions, TTLs, key file paths — in a filePath too, the dev file, what a tracked .env.example
# publishes, short values, a dangling symlink, a deleted tracked file, an unreadable file or directory), the dev checks
# (tripwire, nested name, glob declaration), fail-closed (image blocks kept), that a repository's core.fsmonitor never
# runs, a time bound (1 MB over 10,000 files), the hooks.json pin and mutated guard copies that go red — under the running bash and a real /bin/bash 3.2. Keep green.
bash scripts/test-secrets-mask.sh

# Visual measure — scripts/visual-measure.sh (slice-113, D44, epic-009) is the measurable half of the browser check before
# hand-over: it reads a slice plan's <!-- craft:visual --> block in ## Test Strategy (pages, optional modes / login / server;
# the grammar is in its header), judges the server command against the user's deny / ask rules first, starts it in its own
# process group and stops it after, drives agent-browser per page × width (768 / 1024 / 1280 / 1920) × mode, measures
# horizontal overflow (the page, and an element past its box that does not scroll on purpose) with a screenshot each into a
# self-ignored .craft/visual/<slice-id>/run-<r>/, and appends a round under ## Visual Evidence. A check that cannot run says
# why (RESULT=cannot-run, exit 0 — an internal error too) and never passes. Covers, against an agent-browser stub: none /
# fenced / malformed blocks, pass counts, page and container overflow, the cannot-run reasons (tool missing / too old,
# python3 missing, unreachable, an error page, redirected — the query never written —, never holding still, viewport or
# mode not applied, a screenshot not written, a server on its port already, never ready or gone during the run, a server or
# browser command refused by a deny / ask rule, a file:// page outside the project or a secret one), the human's
# AGENT_BROWSER_* session settings filtered, login only as --restore <key> --restore-save never with no cookies / storage /
# state command, agent-browser's working directory, a SIGTERM during the server's wait, append-only rounds, the section's
# placement, self-ignore and tree-dirt-state.sh; then real http.servers from the block, and a real browser run (a too-wide
# table, a table rendered after load and html,body{overflow-x:hidden} fail and are named; overflow-x: auto, an ellipsis
# and an .sr-only label do not; a 404 page is cannot-run) — agent-browser not usable prints a SKIP line. Since slice-115
# the login: `- login :: restore <key> check-text "<t>" | check-url <g>` (a marker required, no check-fn, a key of at most
# 32 characters), only agent-browser's restoreStatus `loaded` goes on (a failed marker check is exit 0 there) — any other
# status is cannot-run session_* with SAVE_CMD=; every call carries visual-browser.sh's deny-default action policy; `--login`
# parses only; scripts/visual-login.sh saves once, at the close, after the marker (launched with --restore-save never:
# `always` autosaves a logged-out state over the session). Real runs against a cookie-login server in a short HOME of
# their own: saved → measured, expired at the same URL → cannot-run, a save without the marker leaves the session as it
# was, and a marker the logged-out page shows too is refused before anything opens (`save` waits for it first in a
# session of its own with no saved state — review R1-4; the harness's human logs in through the server, never the
# helper's session); a save the headless restore does not confirm reads saved-unverified (R1-5). A headed save (or an --allow-file-access start) is an explicit `launch` action the policy judges (B1): the stub
# denies it where a policy lacks `launch`, a headed save passes, a copy without it reads not-saved with agent-browser's
# `✗` line as ERROR=, and a real start passes under each policy. Since slice-116 `--serve start|stop` runs the block's
# server for the ui-checker of an autopilot run: against a real http.server, started and left running without holding
# the caller's pipe, its state in .craft/visual/<slice-id>/server.json, start twice refused, stop ending the whole process
# group, a deny / ask rule (also through `exec`), a port in use and a server never ready refused with nothing left running,
# a recorded number another process now holds never signalled, and the plan never written. Since slice-121 also `- login :: form …`: scripts/visual-form-login.sh
# types the tracked seed's account into the page's form at the start of every browser session, for the measure, the ui-checker
# and the demo — its origin checked first (seed tracked, no secret file, the values word for word in it, the host local, after
# a redirect too), one action policy per session (a changed one restarts the browser), the password in no output or
# evidence, a failed login cannot-run login_*; pass again after every session expired on the server, for real; mutated
# copies go red. Keep green.
bash scripts/test-visual-measure.sh

# Visual findings — scripts/visual-findings-state.sh (slice-114, D44, epic-009) is the record of the ui-checker agent's judgement:
# `append` turns the checker file the agent wrote (.craft/visual/<slice-id>/run-<r>/checker.md — finding / dismissed / note /
# cannot-run lines, the grammar in its header) into a `### Check <c> — <UTC> · run <r>` round under ## Visual Evidence, numbering
# the findings V<c>-<n> and reading the clock itself; `state` reads the last round back. The verdict is DERIVED from the lines,
# never read: pass only without a Heavy finding, a malformed line is doubt, and so is a `fail` measurement of the judged run that
# no finding at that place and no dismissal answers (a measured overflow passed over in silence). A screenshot a finding names
# must exist under .craft/visual/. It also covers scripts/visual-browser.sh, the checker's one door to agent-browser: an allowlist
# of commands and flags (no cookies / storage / state / eval / requests, no global flag such as --restore / --profile / --cdp, no
# `wait --fn`), screenshots only into the evidence directory, a file:// page only inside the project and past the secrets guard,
# an own session, the human's AGENT_BROWSER_* session settings dropped (--dropped-env, the one list — visual-measure.sh reads it)
# and the human's agent-browser config never loaded (--neutral-config: an empty `--config` on every call, visual-measure.sh's too)
# and every call judged against the user's deny / ask rules both as it runs and as a rule names it. Plus the pins on /craft:test
# 5a (measure → ui-checker → append → the Visual check block → the human's choice; the spawn's model pointer and fallback, in place
# of the frozen test-model-enum.sh lists) and on agents/ui-checker.md (its checker format bound to the helper header). Since
# slice-115 also visual-browser.sh's three action policies (measure / checker / login: default deny, agent-browser's action
# names, `launch` in each, no cookies / storage / state, evaluate only for the measure) and the login it reads from the slice plan itself
# (one plan, through visual-measure.sh --login): restoreStatus `loaded` passes, any other status exits 5 with SESSION= and
# SAVE_CMD= and holds the page's output back; pins on ui-checker.md and 5a (the expired session, the save command). Since
# slice-116 (`visual-check-loop`) also `loop` — the autopilot's check → finding → fix → check rounds, derived from
# ## Visual Evidence and never stored: the failing rounds since the last pass, CAP=3, TRIP=cap or returning (a Heavy finding
# at the same <page>@<where> as in the round before; Light never), a cannot-run round neither counting nor resetting — and
# `land`, /craft:execute a3's lock (no block or Phase 5 by the human: yes; block + fail / cannot-run / none / stale, or a
# full verification round after the passing check: no) — and `accept` (review R1-1): the human's `[W]` in an interactive
# /craft:test records an `### Accepted` round that `land` lands on (accepted_by_human) while it is the section's last and
# no full verification round is newer, and that `loop` reads like a pass; plus the pins on /craft:test's Subagent Mode
# step 0b (which never runs `accept`), its `[W]` branch, the slice-builder, a3 and the planner's visual-block rule, with
# mutated copies that go red. Keep green.
bash scripts/test-visual-findings-state.sh

# Epic visual gate — the epic check before an autopilot run's merge question (slice-117, D44 → Evidence): as each slice
# lands, scripts/visual-measure.sh --collect carries its <!-- craft:visual --> block into the epic plan's ## Test Strategy
# (pages united, an equal line once; a page named by another URL or a differing login / server / design line is a
# `- conflict ::` line, which the epic measure reads as cannot-run), and scripts/visual-findings-state.sh gate is the lock
# before a5: open without a block, or on a passing check / the human's `accept` newer than the epic branch's last commit
# outside .claude/plans/ — with every slice's demo block carrying a `- Visual check:` line of a3's five forms; closed
# otherwise, with REASON=. Covers collect (placement above ## UX Demo Script, idempotency, union — light never dropped —, every conflict kind, none /
# malformed writing nothing, a section without a block, a fenced decoy, CRLF, an unwritable plan, usage), gate against real
# git fixtures (pass, older, a plans-only commit that does not age the check, fail, cannot-run, no check, accepted then
# aged, slice_unchecked — each of a3-visual's four phrases read off the section and passed —, branch_unreadable, no block,
# read-only, usage, the epic note of `accept`), and the pins on references/execute.md (a3 → a3-visual → a4-epic-check: the
# gate, the budget guard and a leftover server's stop before the measure, the stop's next steps per reason → a5's gate
# first; a4's budget stop before the epic check), the router's map and agents/ui-checker.md — mutated copies go red. Keep green.
bash scripts/test-epic-visual-gate.sh

# Demo steps and their data — scripts/demo-steps-state.sh (slice-118, D44 → Test data) is the one reader of a slice plan's
# <!-- craft:demo --> block in ## Test Strategy (`- step <n> :: <action> :: data none | <what exists> | missing: <case> |
# seed: <case> → <file>`, the grammar in its header): a slice with a visual block but no demo block, a `missing:` step, a
# `seed:` without its `Seed:` sub-task or a malformed block is open. plan-gate-state.sh counts it as DEMO_OPEN and the
# autopilot's plan gate withholds [Y]; /craft:plan step 3b asks about missing data and P7 checks it; a3, /craft:test 5a and
# the ui-checker take Try this from the block. Covers every data kind, the STEP= format, every malformed shape (a kind word
# misspelt, a placeholder), a `Seed:` sub-task covering only up to its file's end, a fenced decoy, a marker outside the
# section, CRLF, read-only, usage, and the pins on plan.md (3b, P7 only warns, Subagent Mode, an architect's note never
# answering `missing:`), the template, slice-planner, test.md 5a, ui-checker, a3 and the plan gate's `Demo step` line —
# mutated copies go red. Keep green.
bash scripts/test-demo-steps-state.sh

# Acceptance demo — the hand-over at an autopilot run's end (slice-119, D44): for an epic with pages a5 prints a brief
# (scripts/epic-digest.sh --brief), then `a5-acceptance` asks demo / click / skip, and only then comes the merge question.
# scripts/visual-demo.sh runs the demo — start (server, visible window, recording .craft/visual/<epic>/demo.webm), step,
# stop — through scripts/visual-browser.sh --demo (the checker's allowlist, a `demo` action policy, a session of its own).
# Covers the brief and the click list byte-equal, every refusal, every cannot-run reason, an expired login, no ffmpeg, a
# failed step, an interrupted demo, window and server closed after each; a real headless browser run whose film decodes
# (agent-browser or ffmpeg not usable prints a SKIP line); the pins on a5 / a5-acceptance, mutated copies go red.
# Since slice-122 also the same choice in an interactive /craft:test 5a: visual-demo.sh with a slice plan (the server 5a
# started taken over, running again after the demo), and the pins on commands/test.md and on `demo-drive`, the one
# description of how a demo is driven, which both callers read.
# Since slice-123 also the pins on `demo-drive-chrome`, the demo in the human's own Chrome (offered only when connected).
# Not shown by it: the demo in a visible window or in Chrome — a harness cannot call MCP tools. Keep green.
bash scripts/test-acceptance-demo.sh

# UI paths — scripts/ui-paths-state.sh (slice-120, D44 → Which slices) is the one reader of a stack-pack's UI declaration
# (`references/ui.md`: UI paths, asset build, seed location, layout-test tool; the grammar in its header) and matches it
# against what a slice changed (uncommitted, untracked, committed under its `Slice:` footer). A slice that touched a page
# and names none in a visual block is held by visual-findings-state.sh `land` (a3) and shown in /craft:test 5a; only the
# human releases it — `- no visible change :: <reason>`, logged by a1 before any builder runs — or lands it with `[W]`.
# Covers every STATE= against real git projects and the real packs, the release (unlogged, reworded, another slice's or
# epic's, in an example), malformed declarations, a user's pack, doubt, read-only, usage, the call sites; mutated copies
# go red. Keep green.
bash scripts/test-ui-paths.sh

# Run THIS working tree as the plugin for one session (replaces the installed craft@craft;
# verified with Claude Code 2.1.270):
claude --plugin-dir /path/to/this/repo
```

This repo has no build tooling and no conventional test framework — it ships Markdown
commands/skills, JSON manifests, and Bash hooks. The forty harnesses above are the
exception: they cover the `hooks/` + `scripts/` Bash surface, the phase-transition
graph the command Markdown encodes, the published docs-site's sync with the
plugin surface, the plugin runtime's drift from the working tree, the required toolchain,
the CRAFT local-state gitignore, the handoff-marker lifecycle, the review findings record, the execute re-run state, the plan round trip of parallel worktree mode, the secrets guard, its onboarding helper, the secrets mask, the tracked plan's landing under protected main, the epic entry ↔ slice-ID link, the autopilot's plan gate, the autopilot's log, the autopilot's run-start briefing, the autopilot's epic-end digest, the epic close and its archive template, the autopilot's budget guard, the autopilot's cache guard, the auto slice flow's verdict, the auto flow's pause request, the choice-prompt sites' binding, which worktrees are CRAFT's, the stack-pack contract, prime's status lines, the one reader of a reference section, the statusline tap's wiring, the single declaration of the allowed model values, the
single definition of what counts as an example rather than content, delete-safe closing, the autopilot's verification by command, the visual check's measurement, its judgement, the epic check's gate before the merge question, the demo steps' data, the match of a slice's diff against its stack's pages, and the acceptance before the merge question.

## Dogfooding Is Not Self-Verification

A normal session executes the **installed** CRAFT (`~/.claude/plugins/cache/craft/craft/<version>/`,
copied from the GitHub marketplace), **not** the files in this repo. Command prose, hooks, agents
and plugin-resolved paths (`${CLAUDE_PLUGIN_ROOT}/…`) come from that installed copy, so editing them
changes nothing about the session that makes the edit — the reviewer reads the new file while the
runtime obeys the old one. The exception: files a command reads by a **relative** path (e.g.
`skills/senior-developer/SKILL.md` in `/craft:prime` step 2) resolve against the project root, and in
this repo that is the working tree. So:

- `/craft:prime` step 5c shows `⚠ Plugin runtime ≠ working tree` with the differing files — from the
  first release that ships step 5c, or right away in a `--plugin-dir` session.
- To exercise changed command behavior, start a fresh session with `claude --plugin-dir <repo>`.
  Push + `/craft:upgrade` alone does **not** refresh the installed copy: `plugin.json` pins
  `version`, and Claude Code skips an update whose version it already has — only a release
  (version bump + push) does.
- Phase 5 here runs on automated evidence (see `rules.md` → Workflow Rules): the running session
  can show scripts and harnesses only; changed runtime behavior is shown by a headless probe
  (`claude -p "<command>" --plugin-dir <repo>`, run from a scratch copy) — or stated as unshown.
- A nested `claude` probe started **inside** this repo runs the SessionStart hook, which deletes
  `.claude/plans/.primed` and un-primes the running session — start probes from another directory.

## Workflow

Every session starts with `/craft:prime`, auto-triggered by the SessionStart hook. To
plan new work: `/craft:plan <feature-name>`. To resume open work: `/craft:continue`.
