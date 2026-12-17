# Intent

> What we want and why. Keep this file under ~80 lines — it loads on every `/craft:prime`. Operational instructions (verifiable against State) belong in `rules.md`, not here.

## Product Vision

CRAFT is a Claude Code plugin that wraps a disciplined, language-agnostic coding
workflow into reusable slash commands and skills. Dropped into any repository — shell
script, library, REST API, full-stack app, infrastructure code — it guides the agent
through the same phased loop with the same controls every time. Core principle:
universality with **human control concentrated at the hard phases** (planning,
recap, review, escalated bugs); execution is delegated to safe, parallel agent work —
or, in the opt-in **autopilot mode**, narrowed to one plan gate and an epic-end sign-off.

## Active Goals

All seven original capabilities have shipped — hierarchical planning (B, slice-007), bugfix
autonomy (F, `skills/debug`), parallel worktree execution (C+D+E, slice-009), per-phase model
switching (G, slice-010), and onboarding language config (A, slice-012).

**Next capability: autopilot mode (D32)** — hands-off epic execution behind one plan gate;
design record in `.claude/project/design/autopilot-mode.md`, to be built as an epic.

## Architectural Decisions

The full decision log (D1–D44, with reasoning) lives in `brainstorm-decisions.md`;
the build blueprint in `plugin-architecture.md`. Headline decisions:

- **Two-tier model** — the plugin ships the universal shell; projects keep
  language/framework specialists locally, lazy-loaded. *Why not one monolith:* a
  universal workflow must carry no stack-specific weight.
- **`/craft:` namespace + single `/craft` entry skill** — avoids collisions with
  reserved names (`/plan` vs. Plan-Mode) and project-local command overrides.
- **Personality Autoload (D27)** — 3 tiers: Senior-Developer baseline, monolithic
  stack-packs, project overlay in `rules.md`.
- **Review as its own phase (D28)** — code review precedes Commit, with a
  severity × fix-nature findings rubric. A re-review sees every earlier round and verifies it
  first (slice-037): independence comes from the fresh context window, not from blinding — a
  blind reviewer cannot check the previous round's fixes on purpose.
- **Concentrated-control execution (D29)** — human owns hard phases (planning,
  recap, review, escalated bugs); execution is delegated to parallel agents in
  git worktrees. *Why not constant per-step control:* the per-step model is too
  slow once finely planned work can be parceled out and run in parallel.
- **Autopilot as opt-in inversion (D32)** — in an explicitly started autopilot run the human
  touches only the epic definition, one plan gate and the epic-end sign-off (plus escalations);
  agents plan, build, verify, review and commit on an epic branch — Phase 5 verified by a helper that
  runs the slice's committed checks (the user's deny / ask rules first), never by an agent's report —
  and so is every autonomous fix attempt on a bug, against a protocol two agents froze (slice-053) —
  and the product feel moves to the epic-end demo script (D35). *Why opt-in, not default:*
  product feel and direction calls still need a human — outside autopilot, D21/D28/D29 apply
  unchanged, except that this repo pilots an evidence-based Phase 5 (D21) with a two-pass
  review (D28) — see D33.
- **Durable Capture** — planning/design output is written to a durable artifact in
  the same turn it is produced ("chat is not storage"); a routing table sends each
  kind to its home, with cross-cutting design knowledge (neither *why* nor *how*)
  living in `.claude/project/design/`. *Why a canonical home:* projects were inventing
  ad-hoc concept docs; a named slot closes the gap instead of codifying the workaround.
- **Prose is not checkable — markers are (slice-031)** — CRAFT's commands are Markdown prompts,
  so the phase graph they implement cannot be verified by grepping them: a search for a status
  literal cannot tell the sentence that *prescribes* a write from the one that *forbids* it.
  Affirmative writes, reads and delegations therefore carry machine-readable markers, the graph is
  declared once in `skills/workflow/SKILL.md`, and a harness binds the two. *Why not just grep:*
  five review rounds proved it green while checking nothing — a deleted routing branch stayed
  green because its literal survived in a "never write this" sentence. **What a marker does not
  do:** it binds its own *presence*, never the *meaning* of the prose beneath it. Keep the marker
  and invert the sentence and the check still passes. That residual is deliberate and disclosed;
  the alternative is a checker that must understand English, which is not a thing we can build.
- **Derived state over cleanup (slice-036)** — a worktree handoff marker is not deleted by the
  commands that resolve it; whether it still means "human needed" is derived from the slice plan's
  status, which is the truth. One helper decides, and doubt means live. *Why not* "every resolver
  deletes the marker": six resolvers, and one forgotten one brings the stale marker back — a
  derivation cannot be forgotten. *Why doubt means live:* a wrongly hidden handoff makes a waiting
  slice invisible; a wrongly shown one only costs noise.
  A `/craft:execute` re-run follows the same rule (slice-038): what an earlier run left behind —
  worktrees, merges, a stopped slice — is derived by one helper and built on, never re-created, and a
  state nothing accounts for stops the run instead of being overwritten.
  So does an epic's link to its slices (slice-041): an entry's slice-ID is live while the slice has a
  plan or an archive, and dead once it has neither — an aborted slice frees its entry for the next
  `/craft:plan` without any removal path having to unlink it. It holds only while slice-IDs are never
  handed out twice.
  So does a marker's hold on the human (slice-042): it is bound to its episode — the plan's pause or block
  stamp, or its review round — so a status re-entered for another reason never revives it; the human's
  answer moves the plan off `paused` in one place (`/craft:continue`), and a value the helper cannot
  confirm still means live.
  So do the review ping-pong breaker's counters (slice-052): rounds and reopens are read from the findings record by
  `review-findings-state.sh`, never stored — a counter a writer forgets to bump cannot exist.
  So does the autopilot's plan gate (slice-054): whether it is still owed is read by `plan-gate-state.sh` from the
  plans' `Planned-by:` marker and the log's approval line — it returns after `[N]` or a crash and never after `[Y]`.
  So does the plan review's budget (slice-055): the architect's rounds, the open findings and the autonomous revision
  rounds left in a planning pass are read by `plan-gate-state.sh` from the epic plan's `## Plan Review` — an unreadable
  line counts open and ends the autonomy.
  So does an epic's close (slice-061, slice-062): whether `/craft:commit` may close it is read by `epic-close-state.sh`
  from the epic plan and git — an autopilot epic needs a5's merge line, a sequential or hand-worked one only every entry
  landed; either way only a merge commit holding the branch tip counts as merged, never "is an ancestor".
- **CRAFT's own files are not the human's work (slice-039)** — which paths count as uncommitted
  work is decided once, by `scripts/tree-dirt-state.sh`: plans, ID counters and local state never
  block `/craft:execute` or `/craft:commit`. The flip side is that a command commits only what it
  wrote (pathspec commits; the human's changes stay theirs), and an epic worktree is created only from a
  base that holds its plan byte-identical, while a slice's plan is handed into its worktree and read back
  (`plan-roundtrip.sh`, slice-067). *Why not* let the clean-tree check count everything: it
  made plan files the human's problem and was, by accident, the only guard keeping worktrees off
  stale plans. Removing it without moving that guard (round-1 review) proved the guard was real.
- **CRAFT never goes around a permission rule (D34, slice-050)** — when the user's settings deny or
  ask on removing files, CRAFT moves what it closes into the read-blocked `.claude/plans/.closed/`
  instead; a helper never deletes — it hands the command to the agent, so Claude Code's permission
  check stays the final judge — and the execute lock carries its state instead of being removed.
  *Why:* a rule set on purpose is the user's boundary; a script that deletes passes around it
  whenever detection misses a rule, while the split turns such a gap into a prompt or a stop.
- **Approve ≠ merge on protected `main` (epic Decision D)** — in a project whose profile
  sets protected-`main` PR mode, `/craft:commit` runs `gh pr merge` itself, but **only after
  a real human GitHub PR approval** (never `--admin`, so branch protection genuinely gates
  it). A deliberate reinterpretation of the Senior-Developer baseline's *"do not self-merge;
  the human decides on review and merge"*: the human **approves**, the system merges.
  *Why:* collapses the flow to "everything in the PR → approve → auto-merge" while the human
  stays the real gate.
  A tracked plan leaves the trunk the same way (slice-040): its removal is the PR's last commit, and
  the second pass drops the local copy before it syncs, so the trunk moves in one merge from "plan
  present" to "plan gone + archive present". *Cost:* until that merge the in-place checkout holds the
  live plan as an untracked file.
- **Secrets are enforced, not trusted (F11, slice-106)** — CRAFT keeps a secret file's content out
  of every agent's context with a fail-closed PreToolUse hook (its own `hooks.json` entry,
  `"onFailure": "block"`), not with the model's caution; inside the hook doubt means deny. A project
  can add patterns or exceptions in `rules.md`, but an exception never frees a file outside the
  project or its worktrees. *Why:* the user states to employers that secrets never reach the agent —
  a promise that rests on a model's judgment is no promise.
  The one exception (F14, slice-107): a dev file of a test system the human declared under
  `## Dev Access`, which the guard checks and then answers with `ask` — only the human's click (or a
  recorded approval of that exact content, `remember=always`) lets its values in; a required
  `Production-Hosts:` tripwire keeps live credentials out, and doubt still means deny.
  Declarations are written only from the human's answers — by `/craft:onboard` / `/craft:prime`
  word for word (F15, slice-108), never on an agent's own initiative; their helper may name an
  existing secret file in its arguments (the guard leaves the `--dev-file` / `--secret-files`
  values of its plain call unjudged) because it never opens one.

## Non-Goals

- No MCP server for CRAFT (D25) — commands, skills, and hooks suffice for now.
- No per-user profile / behavior-preset system (D11).
- No short-name command shims — the `/craft:` namespace is the only entry surface.
- No per-command model frontmatter — Claude Code does not support it; per-phase
  model selection routes through subagents only. Dialogic phases (Plan, Debug
  autonomous loop) are NOT delegated either outside an autopilot run — their streaming/pause UX is
  incompatible with a subagent boundary (slice-010); inside one there is no one to ask, so planners
  (slice-054) and the debug loop (slice-053) run as agents behind the plan gate and the end stops.

## Open Questions

(none currently)
