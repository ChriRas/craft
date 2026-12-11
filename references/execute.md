# /craft:execute — reference

> The assertions, paths and formats of `/craft:execute` (`commands/execute.md`), one anchored section each, in the
> order of the command before the split — the command names them in its `## Sections` list, in reading order, and
> reads each with `scripts/reference-section.sh` when it runs it (slice-102, epic-008). A plugin-root placeholder here
> is not filled in: the command says what to use instead.

<!-- craft:anchor pre-a1 -->
### A1 — Project is onboarded

`Read` `.claude/project/intent.md` and `.claude/project/rules.md`. Both must exist and be non-empty.

Failure → abort: *"Project is not onboarded. Run `/craft:onboard` first."*

<!-- craft:anchor pre-a2 -->
### A2 — Target plan exists

For `epic-NNN`: `Glob` `.claude/plans/epic-<NNN>-*.md` — exactly one match.
For `slice-NNN`: `Glob` `.claude/plans/slice-<NNN>-*.md` — exactly one match.

Failure → abort: *"No plan found for `<target>`. Run `/craft:plan` or `/craft:epic` first."*

<!-- craft:anchor pre-a3 -->
### A3 — Working tree clean on `main`

`Bash` `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tree-dirt-state.sh"` must report `DIRTY=no`, and the current branch must be `main` (or the project's configured trunk — read from `rules.md` `## Deployment` if specified). Which of CRAFT's own files — plans, ID counters, local state — do not count as uncommitted work is defined once, in that helper; its `DIRT=` lines name what does. A helper that cannot run (non-zero exit) fails A3.

Failure → abort: *"Working tree is not clean / not on main. Commit, stash, or move to main before `/craft:execute` — worktrees require a clean starting point."*

**Exception — a sequential epic target** (`Epic Mode: sequential`) **or an autopilot run**. Skip A3; Procedure step 1c
judges the tree and the branch instead (an autopilot run first settles its epic branch in a0, which runs after A4 and before A6 — see A6). A re-run of a sequential epic legitimately finds the one
slice an earlier invocation left open — its uncommitted work on the trunk (`direct`), or its
`<slice-id>-<slug>` branch checked out (`pull-request` + `Protected-main: yes`, including a slice
mid-landing at `Status: awaiting-approval`) — and only the helper can tell that apart from a dirty
tree or a wrong branch nobody accounts for. Every other target still requires a clean trunk here.

<!-- craft:anchor pre-a4 -->
### A4 — No concurrent execute run

`Bash` `bash "${CLAUDE_PLUGIN_ROOT}/scripts/execute-lock.sh" check --project "<project-root>"`. The lock is state, never
removed (B19): whether a new run may take it is the helper's fixed rule, not a judgment of yours — act only on its
`DECISION=`. `proceed` or `takeover` → continue (step 1 takes it). `confirm` (`REASON=own_process`) → the lock is held
by this very Claude Code session, and only the human knows whether that run has ended: its builders may still work in
the background. Ask, Level 0 (<!-- craft:choice --> with `AskUserQuestion`, two options; where the tool is not available, as text) — *"The run lock is held by this session (target `<TARGET>`, since `<SINCE>`). Is a
`/craft:execute` run from this session still working? [N] no, it ended (e.g. interrupted with Esc) — release it and go
on · [Y] yes — stop"*. Only on `[N]`: release the lock (read `step-1` — the plain release, which this process may run because
it owns the lock; never `--force`), then continue. Any other answer → abort: *"A `/craft:execute` run from this session
is still working (target `<TARGET>`). Re-run `/craft:execute` once it has ended and answer [N]."* — no `--force` line:
the lock is this session's, and forcing it would free a running run's lock. `stop`, or a helper that cannot run →
abort:
*"Another `/craft:execute` may be in progress — the run lock is held by process `<OWNER_PID>` (target `<TARGET>`, since
`<SINCE>`; reason `<REASON>`). Wait for that run to end. If you are sure no run is active, release it yourself:"* — and
after the message, as its own top-level code block (never inside the quoted sentence), the command
`bash "<plugin-root>/scripts/execute-lock.sh" release --force --project "<project-root>"` with both paths resolved to
absolute paths. Never run that `--force` yourself — it is the human's.

<!-- craft:anchor pre-a5 -->
### A5 — Plugin manifest readable

`Read` `${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json`. Must parse as JSON with a `version` string.

Failure → abort: *"Plugin manifest unreadable — version cannot be recorded in epic/slice frontmatter. Re-install the plugin."*

<!-- craft:anchor pre-a6 -->
### A6 — DAG resolvable

**An autopilot run settles its epic branch first:** run the Autopilot run's **a0** after A4 and before this assertion.
The helper below reads archives from the working tree, and a slice that landed on the epic branch has no plan and no
archive on the trunk — read from there it is `missing`, and the rejection would send the human to re-plan work that
has landed (slice-049 review R1). Because a0 has already changed the checkout, **every A6 rejection in an autopilot run
also says so**: the checkout is now on `<epic-branch>` — go back with `git checkout <trunk>` to work elsewhere, or fix
the epic and re-run, which keeps the branch.

For an epic target: resolve every entry of `## Slice Decomposition` through the helper that defines the entry format —

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/epic-entry-link.sh" resolve "<epic-plan>"
```

— run from the project root. Its output lines (per entry, per ignored line, the counts and `RESULT=`) and what each state means are defined in the helper's header. Here: `STATE=plan` resolves the entry to its `PLAN=` path, `STATE=landed` to its slice-ID. Anything else rejects the epic, naming the entry and its fix; print every command with the plugin root resolved to its absolute path and quoted arguments, to run from the project root:

- `ENTRY_COUNT=0` → *"no decomposition entries found in `<epic-plan>` — check its `## Slice Decomposition` heading"*.
- an `IGNORED LINE=<n> TEXT=<text>` line → *"line `<n>` of `<epic-plan>` is not read as an entry (`<text>`) — write it in the entry format, or close the fence"*; every such line is named.
- `unlinked` → *"entry `<ENTRY>` names no slice-ID — plan it with `/craft:plan` (which links it), or link the slice that already exists or has landed: `bash "<plugin-root>/scripts/epic-entry-link.sh" link "<epic-plan>" "<ENTRY>" <slice-id>`"*.
- `missing` → *"`<SLICE>` on entry `<ENTRY>` has neither a plan nor an archive — the slice was aborted; plan the entry again with `/craft:plan`, which offers it and replaces the dead ID — or, when a slice that refines it already exists (a re-plan), link that one: `bash "<plugin-root>/scripts/epic-entry-link.sh" link "<epic-plan>" "<ENTRY>" <slice-id>`"*.
- `ambiguous` → *"several plans carry `<SLICE>` — remove the stray plan"*.

A helper that cannot run rejects too. Then read each resolved plan's `Depends-On:` frontmatter, build the dependency graph and reject a cycle.

**In an autopilot run, `unlinked` and `missing` do not reject:** those entries are the planning stage's work (Autopilot
run → **ap**, after the lock), which plans them and runs this assertion again once the human has approved the plans.
Every other rejection above stands, and the dependency graph here covers the entries that already resolve.

For a single slice target: trivially one-node graph. If the slice has `Depends-On: [...]` entries that are not yet committed (not present in `.claude/project/slices/`), abort: *"`slice-NNN` depends on slices that have not yet been committed: `<list>`. Either commit them, run them as an epic, or remove the dependency."* Note: lone-slice mode performs only a depth-1 dependency check; transitive cycles via already-archived slices are not re-validated because archived slices were cycle-checked at their own execute time.

Failure → abort with the specific issue: cycle, missing slice plan, or unresolved dependency.

<!-- craft:anchor pre-a7 -->
### A7 — Epic targets use Epic Mode, not Execution Mode

`Execution → Mode` (`worktree` | `in-place`) governs **single-slice** targets only. For an
**epic** target the path is chosen by `Epic Mode` (step 1b): `parallel` → the worktree
fan-out; `sequential` → the epic's slices run one-by-one in place. So a project-wide
`Execution → Mode: in-place` setting does **not** conflict with an epic target — the epic
simply follows its `Epic Mode`. This assertion is informational: there is no invalid
Execution-Mode × target combination to reject.

<!-- craft:anchor step-1 -->
### 1. Acquire the lock

The run lock is `.claude/plans/.execute.lock`, and `scripts/execute-lock.sh` is its only reader and writer — its header
defines the lock's states and the takeover rule. It is **never removed** (a user may deny removing files, and a lock
that could only be released by removal was never released — slice-049): its content says `held` or `released`.

- **Take it:** `bash "${CLAUDE_PLUGIN_ROOT}/scripts/execute-lock.sh" acquire --project "<project-root>" --target
  <epic-NNN|slice-NNN>`. `RESULT=acquired` or `taken_over` → go on (a takeover names the stale owner in `REASON=`; say
  so in one line). `RESULT=refused` → abort with A4's message; `REASON=no_identity` means this Claude Code gave the
  command no `CLAUDE_PID`, so no owner can be recorded — abort and say so: *"update Claude Code to v2.1.214 or later
  (the first release that sets `CLAUDE_PID`)"*. No `RESULT=` line, or a non-zero exit other than 10 (`ERROR=write_failed`:
  the lock could not be written) → abort as A4 does, naming the error; nothing is running yet.
- **Release it** — wherever this command says *release the lock*: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/execute-lock.sh"
  release --project "<project-root>"`. `RESULT=released`, `unchanged` or `absent` → released. `RESULT=refused` → surface
  it (`⚠ Execute lock not released: <REASON>`) and go on; P4 reports it. Never delete the lock file, and never run
  `release --force`.

Release only a lock **this invocation** took (step 1 `RESULT=acquired` or `taken_over`): at the release points of its
path, and on any abort after step 1 (one exception: a5's closing log line that did not land keeps it held). An abort in A4 or at step 1's refusal releases nothing — in this session a plain
release would succeed on a running run's lock (both share `CLAUDE_PID`) and free it.

<!-- craft:anchor step-1c -->
### 1c. Read what an earlier run left behind

Not on the in-place path (its i1 keeps its own branch check). A re-run of `/craft:execute` builds on
the worktrees, branches, merges and stopped slices an earlier run left behind — it never re-creates
them (`git worktree add -b` aborts on an existing branch). What exists is decided in one place, the
helper. Run it once, read-only, before anything is created:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/execute-resume-state.sh" --trunk <trunk> [options] <slice>...
```

Each `<slice>` is what A6 resolved it to — its plan path, or its slice-ID once it has landed.

- worktree path, epic target — `--epic <epic-plan>` and every slice of the epic;
- worktree path, lone slice — its plan;
- sequential epic path — `--mode sequential --landing <direct|pull-request>` and every slice of the
  epic;
- autopilot run — `--mode sequential --landing direct --trunk <epic-branch> --slices-from <epic-plan>` and **no**
  slice list: the helper reads the epic's slices off its entries, so the master cannot pass a wrong one (slice-057's
  probe 1 passed the epic plan itself as a slice, B23). The epic branch is where each slice lands, so to the helper it
  is the trunk (a `wrong_branch` then means the checkout is not on the epic branch);
- `--branch-pattern '<p>'` / `--path-pattern '<p>'` when `rules.md` `## Worktree Settings` overrides them.

Which `ACTION=` / `REASON=` a situation yields is defined in the script's header, not here. Act on
the result:

- **`RESULT=conflict`** — abort before any write: release the lock, list every `ACTION=conflict`
  line and a `RESULT_REASON=` other than `-`, and change nothing — no worktree, branch, directory or
  plan. The reason names the fix: `branch_without_worktree` → attach it (`git worktree add <path>
  <branch>`) or delete the branch; `worktree_missing` → restore the directory or `git worktree
  prune`; `worktree_foreign_branch` / `path_taken` → move what sits at the path; `plan_unreadable` →
  repair the plan's `Slice-ID:` / `Slice-Slug:` (`Epic-ID:` / `Epic-Slug:`); `multiple_open` /
  `unknown_status` / `branch_missing` / `branch_exists` → resolve the named slices;
  `epic_merge_in_progress` → finish or abort the merge in the epic worktree; `epic_worktree_dirty` →
  commit or discard what sits uncommitted in the epic worktree; `plan_not_committed` (the **epic line**
  only — a slice's plan needs no commit, step 5 hands it into its worktree) → commit the epic plan on
  the trunk: the epic worktree is a checkout of it, and nothing hands the epic plan in, so an
  uncommitted, ignored or edited one would reach the epic worktree stale or not at all (the
  worktree the epic plan's `plan-landing.sh close` acts on); `dirty_without_open_slice` → the
  changes belong to no slice in flight (a paused or blocked slice counts as in flight) — commit or
  stash them; `wrong_branch` → check out the in-flight slice's `BRANCH=` (`pull-request`) or the trunk.
  Then re-run `/craft:execute <target>`.
- **The helper cannot run** (not found, non-zero exit, no `RESULT=` line) → abort the same way.
  Never read a failing helper as a fresh run.
- **`RESULT=ok`** → hold every line. The worktree path acts on `ACTION=create`, `ACTION=reuse` and
  `ACTION=skip` (steps 3–6); the sequential path on `ACTION=skip`, `ACTION=resume`, `ACTION=held`
  and `ACTION=create` (s1–s2).

<!-- craft:anchor step-2 -->
### 2. Trust the worktree base directory

Worktrees live **outside** the project root (`../<repo>-worktrees/…`), which Claude Code does not trust by default. Without this step every file operation a `slice-builder` performs inside a worktree raises a per-path permission prompt and stalls the autonomous run. The fix is one entry: the base directory that holds all worktrees goes into `permissions.additionalDirectories` of the project-local `.claude/settings.local.json`. Then the whole worktree tree inherits the project root's trust level.

This is a **durable-state mutation on user settings** — never silent. Follow the announce-then-apply flow:

1. **Resolve the pattern.** Use the project's `Worktree path pattern` from `rules.md` `## Worktree Settings`, or the default `../<repo>-worktrees/<slice-id>-<slug>/` when absent.

2. **Check (read-only).** `Bash`:

   ```
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/ensure-worktree-trust.sh" --check --pattern '<resolved-pattern>'
   ```

   The script prints `BASE_DIR=…` and `STATUS=present|absent` and exits `0` (already trusted) or `10` (absent). Any other non-zero exit is an error (e.g. `ERROR=python3_not_found`, `ERROR=settings_unparseable`) — surface it and fall back to telling the user to add `BASE_DIR` to `permissions.additionalDirectories` manually; do **not** proceed to worktree creation until trust is established.

3. **If `STATUS=present`** → already trusted (idempotent no-op on every subsequent run). Note it in one line and continue to step 3.

4. **If `STATUS=absent`** → announce the exact change and confirm once (Level 0; <!-- craft:choice content --> ask the confirmation with `AskUserQuestion` — the content in the question text — two options, `[Y]` first — where the tool is not available, print it as text):

   ```
   CRAFT will add the worktree base directory to permissions.additionalDirectories
   so per-worktree permission prompts don't interrupt the run:

     + <BASE_DIR>   →  .claude/settings.local.json

   This is a personal, local override. Existing permissions are preserved.
   Proceed? [Y] add it (recommended)   [N] skip (expect per-path prompts)
   ```

   On `[Y]` (default), `Bash` the same script with `--apply`. It idempotently merges the entry (never overwriting existing `allow`/`deny`/`additionalDirectories`), creates `settings.local.json` if missing, and re-reads the file to verify it is valid JSON containing `BASE_DIR`. Confirm `STATUS=present` in the output before continuing. It never writes `.gitignore` — a write here would dirty the main checkout mid-run, and `/craft:commit` A3 would later refuse to finalize on it. Its `GITIGNORED=` line reports `scripts/ensure-gitignore.sh`'s verdict for the repository root's `.claude/settings.local.json` (the file it writes, also when the project is a subdirectory of the repository): on `no`, add one line `⚠ <repo-root>/.claude/settings.local.json is not gitignored — cover it from the repository root's .gitignore (when the project is the repository root, /craft:prime offers the CRAFT local-state block, step 4f)` and continue; `yes`, `negated` (the project keeps it visible on purpose) and `unknown` add nothing. On `[N]`, continue but warn that per-worktree prompts are expected this run.

<!-- craft:anchor step-3 -->
### 3. Create the epic-worktree (epic target only)

For an epic target, by the epic line from step 1c:

- `ACTION=create` — `Bash`: `git worktree add <WORKTREE> -b <BRANCH>` rooted at `main` (the line's
  `BRANCH=` and `WORKTREE=`: `epic-<NNN>-<epic-slug>` under `../<repo>-worktrees/`, or the patterns).
- `ACTION=reuse` — an earlier run created it; use `WORKTREE=` as it is. Do not add it again.

For a single slice: skip — the slice-branch is created directly from `main` in step 5 and will merge back to `main`.

<!-- craft:anchor step-4 -->
### 4. Resolve the runnable frontier

A slice whose step-1c line is `ACTION=skip` is done — merged into the epic-branch by an earlier run
(or archived) — and is never spawned. A slice is "runnable" when every entry in its `Depends-On:`
either:
- has been merged into the epic-branch — within this run, or by an earlier one (`ACTION=skip` with
  `REASON=merged` or `REASON=archived`; a slice skipped as `awaiting_approval` is not in the
  epic-branch and satisfies no dependency), or
- is an archived slice (present in `.claude/project/slices/`) for a lone-slice run.

Initially the frontier is every slice that is not skipped and whose `Depends-On:` is empty or satisfied
throughout, by the rule above.

<!-- craft:anchor step-5 -->
### 5. Spawn slice-builders for the frontier

For each runnable slice in the frontier, in parallel:

- By the slice's step-1c line:
  - `ACTION=create` — `Bash`: `git worktree add <WORKTREE> -b <BRANCH>` rooted at the epic-branch (epic target) or `main` (lone slice). Then **hand the slice plan in**, from the project dir: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/plan-roundtrip.sh" in --worktree <WORKTREE> <slice-plan>`. The main checkout's plan — untracked, ignored or edited since it was committed — is copied into the worktree at the same project-relative path, byte-identical, and the helper records the hand-in in `<WORKTREE>/.craft/plan-roundtrip` (a record that hides itself from git; the helper's header defines it). `RESULT=copied` or `unchanged` → go on. `RESULT=conflict`, an `ERROR=` or no `RESULT=` line → this slice is a Failure before any spawn (step 7): name the reason and the worktree. The main checkout is never written.
  - `ACTION=reuse` — the worktree an earlier run created; do not add it again. If `<WORKTREE>/.craft/plan-roundtrip` is absent (that run stopped between `git worktree add` and the hand-in, or predates it), hand the plan in as for `create` (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/plan-roundtrip.sh" in --worktree <WORKTREE> <slice-plan>`): `RESULT=copied` or `unchanged` → go on; a `RESULT=conflict` with `REASON=worktree_changed` means the worktree holds a plan somebody already worked on, which is never overwritten — go on with it and say so in one line (its read-back will then list the missing record, step 6); any other conflict or an `ERROR=` → Failure before any spawn. With a record there is nothing to hand in. Whatever that run left in it — a plan status, a handoff marker — is the subagent's to judge: `slice-builder`'s step 0 decides whether it stops or continues, and where.
- `Bash`: seed the ensure-primed marker in the worktree (idempotent — a reused worktree may have it) — `mkdir -p <path>/.claude/plans && touch <path>/.claude/plans/.primed` — so the **ensure-primed gate** is a silent no-op for the slice-builder. The orchestrator has already primed on `main` and briefs the subagent with `intent.md` / `rules.md`; `SessionStart` hooks do not fire for `Task` subagents and the marker is gitignored (absent from the checkout), so without this seed every slice-builder would wrongly auto-run `/craft:prime` inside its worktree. See `skills/workflow/SKILL.md` → *Session Priming Gate → Under /craft:execute*.

<!-- craft:anchor step-5-spawn -->
#### 5. (continued) — Before spawning: the model

- **Before spawning**, settle the subagent's model: follow `model-defaults.md` → **Spawn-Reachable Values** → *What a spawn site must do*, for the agent `slice-builder`. That procedure decides whether this project's override travels with the spawn or is dropped; it is defined once, there. `/craft:prime` reports the value this step will ask for, and this step is what makes that report true — `model-defaults.md` → **Resolution Order** names the project override as source 2, and a source that no spawn site applies is a claim, not a rule. **If that file cannot be resolved** — neither `${CLAUDE_PLUGIN_ROOT}/model-defaults.md` nor `<project-root>/model-defaults.md` exists — spawn `slice-builder` with **no** `model` parameter, and emit `⚠ Could not read model-defaults.md — spawning slice-builder without a model; a project override, if any, was dropped.` That sentence is stated here on purpose and is **not** a second copy of the procedure: it is the one case the pointer cannot deliver, because the file it points into is the file that is missing (B-R7-1).
- Spawn a `slice-builder` subagent via `Task` with the worktree path as its working directory and the slice plan as its target, passing the `model` the bullet above resolved (or none). The subagent runs Phase 4 → 5 → 6 → (optional 7 — skipped if `rules.md` drops Phase 7) → 8 via the existing per-phase commands (`/craft:build`, `/craft:test`, `/craft:recap`, `/craft:refactor`, `/craft:review`).

<!-- craft:anchor step-6 -->
### 6. Collect slice outcomes

Each subagent ends in one of four states:

- **Success** — slice plan `Status: committing` (Phase 8 cleared, no Heavy + needs-rethinking findings open). A reused slice an earlier run already brought there returns Success at once.
- **Handoff** — slice's worktree contains a **live** `.craft/handoff.md` with a stop reason: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/handoff-marker-state.sh" <worktree>` reports `STATE=LIVE` — live vs. stale, and the fallback when the helper cannot run, are defined in `skills/workflow/SKILL.md` → **Handoff marker lifecycle**; this check only reads (renaming a stale marker is `slice-builder`'s step 0). A `STALE` marker is an already-resolved handoff and does not make a slice a Handoff; classify it by its plan status like any other. The subagent has stopped and surfaced a marker file. One handoff variant is distinct: `Status: awaiting-block-decision` means the subagent hit an out-of-scope blocker and wrote the first-class `blocked` state — the slice plan is at `Status: blocked` (not `paused`), and its resolution routes to `/craft:unblock`, not a plain `/craft:continue`. A second is `Status: awaiting-rethink-decision`: the review handoff does not pause the plan — its plan status and resolution are defined in `/craft:review` → Subagent Mode.
- **Failure** — subagent crashed or returned an unstructured error.
- **Held at start** — the subagent stopped in its step 0 without a live marker and emitted the paused line with `reason=` (e.g. `plan-held`: a human holds the slice at `paused` / `blocked`). Surface it with the slice-ID, the worktree path and that reason, like a Handoff; the plan says what the human still has to do.

<!-- craft:anchor step-6-success -->
#### 6. (continued) — Each success: commit, read back

For each success, in this order — a failed substep makes that slice a Failure (step 7), and it is not merged:

1. **Commit the slice's work on its branch, inside the worktree.** Nothing before this step committed (the build never does, and neither does the builder), so this is where step 1b's per-sub-task commits are made. What is committed is decided once, by the helper, from the project dir: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/tree-dirt-state.sh" --scope slice-worktree --checkout <worktree>` — its `DIRT=` lines (porcelain v1: the change code, then the path relative to the repository root — a path git quotes, because of spaces or non-ASCII characters, is unquoted first, and a rename line `R  <old> -> <new>` names both paths) are exactly the slice's work. Plans, `.craft/`, the seeded `.primed` marker and every other CRAFT local-state file are no dirt there, so they never enter a commit. Split and word the commits exactly as `/craft:commit` Steps 1–3 do at Level 2, the way its **Autopilot Mode** applies them (no proposal to wait on) — they define the split, the messages and the footer. This site adds only the mechanics: each commit is a pathspec commit in the worktree — `git -C <worktree> add -A -- <paths>`, then `git -C <worktree> commit -m "…" -- <paths>` — so nothing else goes along. Afterwards the helper must report `DIRTY=no`, and `git -C <worktree> rev-list --count <base>..HEAD` must be above 0 (`<base>` is the branch the worktree was cut from: the epic-branch, else `main`; a re-run whose earlier run already committed has nothing left to commit and is ahead already). A failing `git commit` (a pre-commit hook), work left over, or a branch not ahead of its base (merging it would be the ancestor trap — a no-op that reads as landed) → Failure, with git's reason listed; no read-back, no merge.
2. **Read the plan back** — still from the project dir: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/plan-roundtrip.sh" back --worktree <worktree> <slice-plan>`. The main checkout's plan becomes byte-identical to the worktree's (`Status: committing`, recap draft, review findings, decisions), which is what `/craft:commit`'s A1/A2 read and what makes its Mode Detection pick Slice-finalize. It is a copy of a file, not a status change: write no `Status:` line here. `RESULT=copied` or `unchanged` → go on. `RESULT=conflict` or `refused` (or an `ERROR=`) keeps the slice's outcome — its code is committed and reviewed — but steps 7 and 8 list it as **plan not read back**, with the `REASON=` and its fix: `main_changed` → the main checkout's plan was edited after the hand-in; reconcile the two copies, then make the main plan equal the worktree's (copy it over by hand, after merging the main edit into it if it matters) and re-run — identical plans read back as `unchanged`; `worktree_changed`, `no_record` (a worktree an older run created) and `record_other_slice` → the same hand reconciliation; `not_committing` → the plan is not at `committing` (the builder did not finish), look at it in the worktree. The merge below is not held back by it — the code is committed and reviewed — so for an epic slice the re-run skips it as `merged` and `back` never runs again: the hand copy of the worktree's plan over the main checkout's is then the whole fix. It leaves the record behind the copy, so `/craft:commit`'s release will report `worktree_changed` for that worktree and skip its removal (Step 7 names what to do).

<!-- craft:anchor step-6-merge -->
#### 6. (continued) — Merge, then loop

3. **Only then** merge the slice-branch into the epic-branch (epic target) — subject to step 9's checkpoint, which pauses before it — or stash it for the user-approved final merge (lone slice — see step 8). The order matters: step 9's checkpoint records the slice branch's tip, and after step 1 that tip is the slice's committed work. Merge uses `--no-ff`:

```
git -C <epic-worktree> merge --no-ff <slice-branch> -m "Merge <slice-id> into epic-<NNN>"
```

After a successful merge, mark the slice's dependents as candidates for the next frontier and loop to step 5 until either the frontier is empty (all slices done) or a Handoff/Failure blocks progress.

<!-- craft:anchor step-7 -->
### 7. Surface handoffs and failures

Whenever a slice ends in Handoff or Failure, **the orchestrator does not abort** — it continues spawning any other independent slices in the frontier, then stops once nothing else is runnable. The final output lists every Handoff/Failure with the slice-ID, the worktree path, and a one-line summary from the (live) marker file — for a Failure of step 5's hand-in or step 6's commit, the helper's or git's reason. A Success whose plan was not read back (step 6, item 2) is listed here as well: slice-ID, worktree path, **plan not read back**, the `REASON=` and its fix.

<!-- craft:anchor step-8 -->
### 8. Epic-ready or slice-ready prompt

When the frontier is exhausted:

- **Epic target, all slices succeeded** → epic-branch has every slice merged. Emit `Epic <epic-NNN> ready for review` with the checkout hint (`/craft:checkout epic-NNN` or `/craft:checkout slice-NNN`). Do **not** merge the epic-branch into `main` — that is the user's explicit step via `/craft:commit` after review.
- **Epic target, some slices stopped** → emit a partial-readiness block listing succeeded, handoff, and failed slices. The user resolves the handoff/failure slices (typically via `/craft:continue` inside the stopped worktree — a slice stopped on `awaiting-block-decision` is `blocked` and routes on to `/craft:unblock`) and re-runs `/craft:execute <epic-NNN>` to pick up where it left off — step 1c reuses the stopped worktrees and skips the merged slices.
- **Lone slice skipped** (step 1c `ACTION=skip`) → nothing to run. `REASON=merged`: emit that `<slice-NNN>-<slug>` is already merged into `main`. `REASON=awaiting_approval`: emit that its PR is open and waits for approval. Either way recommend `/craft:commit`, which completes the slice.
- **Lone slice succeeded** → emit `Slice <slice-NNN> ready for review` and the checkout hint. The slice's work is committed on its branch and the main checkout's plan reads `committing` (step 6); the slice-branch is not yet merged into `main` — `/craft:commit` does that after user review. When the plan was **not read back**, say so instead, with the `REASON=` and its fix (step 6, item 2): `/craft:commit` has no plan at `committing` to detect until it is.
- **Lone slice handoff/failure** → emit the stop reason and recommend resolving it in the slice worktree (`/craft:continue <slice-NNN>` there), then re-running `/craft:execute <slice-NNN>`: the re-run reuses the worktree, commits the work and reads the plan back (step 6), which is what makes the slice landable by `/craft:commit`.

<!-- craft:anchor step-9 -->
### 9. Respect per-slice review checkpoints

If the epic plan's `## Review Checkpoints` section lists `after slice-NNN`, the orchestrator pauses after that slice's Phase-7 self-review completes — **before** merging it into the epic-branch. Emit `Review checkpoint reached after slice-NNN — /craft:checkout slice-NNN to inspect, then re-run /craft:execute to continue` as part of the run's output, and only then record it as shown, as the last write of that pause: append the line `<slice-id> shown <ISO date> <tip>` — `<tip>` is the slice branch's commit (`git rev-parse <slice-branch>`) — to `<epic-worktree>/.craft/checkpoints.md`, at the epic worktree's **root** (where a slice worktree keeps its handoff marker). A run interrupted before that line pauses again next time, never merges unseen. Whenever this step writes or reads the record, it first makes sure `<epic-worktree>/.craft/.gitignore` exists: when the file is missing it writes it with exactly the two lines `/.gitignore` and `/checkpoints.md`; when it exists but lacks one of them (another writer created it first), it appends the missing line; an existing line is never rewritten. That nested file hides the record and itself from git, whatever the project's own `.gitignore` says (a project in a subdirectory, one that does not ignore `.craft/`, one that negates it), and it hides nothing else under `.craft/`.

A checkpoint whose line names this slice-ID **and** the slice branch's current tip does not pause again: the re-run is the human's go-ahead, so that slice is merged like any other success. A line with an older tip does not count — the slice changed after it was shown (a loop-back, a `/craft:continue` in its worktree) — so the checkpoint pauses again and appends a new line. The record is append-only state: CRAFT never edits a line out of it and issues no removal command for the record, its lines or `.craft/` (D34: state lives in content, not in a file's existence, so a user rule that denies or asks on removing files never meets it). Once step 6 has merged the slice, its lines stay and are inert: a merged slice never reaches this step again, and step 1c skips it.

The record lives in the epic worktree, not in the epic plan — the plan sits in the main checkout, where an uncommitted mark would fail A3 in a project that tracks `.claude/plans/`, and stashing it would re-arm the checkpoint. `.craft/` is CRAFT local state; whether or not a project's `.gitignore` covers it at the worktree root (a project in a subdirectory anchors its CRAFT block below that), step 1c does not count the record as epic-worktree dirt. It lives exactly as long as the epic worktree, which is as long as its checkpoints matter, and goes with it through `git worktree remove` (git's command, run at the human-confirmed epic close): the self-ignore keeps it from being an untracked leftover that would make that command fail.

<!-- craft:anchor step-10 -->
### 10. Release the lock

Release the lock (step 1) regardless of success or partial outcome — after Post-Assertions P1–P3 have run and before
P4, which checks this release and therefore runs last.

<!-- craft:anchor in-place -->
## In-place path (Mode: in-place)

Followed instead of steps 1c–10 when `Execution → Mode` is `in-place` (Procedure step 1b).
Single-slice only (A7). No worktree is created, no worktree-trust step runs, and nothing is
auto-committed — the slice's changes stay in the main checkout's working tree until you
release. The lock (step 1) is already held and is released at the end here, just as step 10
does for the worktree path.

<!-- craft:anchor i1 -->
### i1 — Create the slice branch in the main checkout

A3 guaranteed a clean tree on `main`. Create and check out the slice branch **in place** —
no worktree:

```
git checkout -b <slice-id>-<slug>
```

Use the `Branch name pattern` from `rules.md` `## Worktree Settings` if overridden. If the
branch already exists (e.g. a prior in-place run left it behind), abort: *"Branch
`<slice-id>-<slug>` already exists — a previous in-place run may not have finished. Resume it
with `/craft:release <slice-NNN>`, or delete the stale branch before re-running."* Never
overwrite it. Otherwise the main checkout is now on the slice branch with a still-clean tree.

<!-- craft:anchor i2 -->
### i2 — Run Phase 4 in place (no subagent, no commits)

Delegate Phase 4 to `/craft:build` **inline** — the main session follows `commands/build.md`
directly on the slice branch. There is no `slice-builder` subagent and no worktree: that
subagent exists for the isolation and parallelism a single in-place slice does not need, and
running inline is what lets you review the result in your own IDE afterwards. Build works the
sub-tasks to completion and leaves `Status: testing`. Build never commits, so the changes
simply accumulate **uncommitted** in the working tree — exactly the in-place contract.
`Auto-commit: off` is the consistent profile setting for in-place; the review-halt model
holds changes uncommitted until release regardless of the field's value.

If build stops early (a `/craft:debug` loop, an out-of-scope question), that pause stands —
in-place mode surfaces it to you directly (you are present), rather than writing a worktree
handoff. Release the lock (step 1) before you surface it: the run ends there.

<!-- craft:anchor i3 -->
### i3 — Halt before Phase 5

When Phase 4 completes, `/craft:build`'s phase-end bundle will have recommended
`/craft:test` — in in-place mode that recommendation is **superseded** by this halt; do
**not** follow it and do **not** proceed to Phase 5 (`Status: testing`). Instead:

1. <!-- craft:writes status=awaiting-release --> Set the slice plan `Status: awaiting-release` — the dedicated in-place review-halt state.
2. Release the lock (step 1).
3. Emit the in-place halted block (see Output Format): the branch name, that the changes are
   uncommitted in the main checkout for IDE review, and the resume gesture
   `/craft:release <slice-NNN>`.

You do not run Phase 5–9. The human reviews the raw diff in their IDE, then releases with
`/craft:release`, which resumes the slice forward (Phase 5 onward) toward the commit — the
commit happens only after that release.

<!-- craft:anchor sequential -->
## Sequential epic path (Epic Mode: sequential)

Followed after step 1c, instead of steps 2–10, when the target is an **epic** and `Epic Mode` is `sequential`
(Procedure step 1b). It runs the epic's slices **one-by-one in dependency order**, each built in
the main checkout and landed per slice (the Merge Workflow note below picks the landing style),
halting for review between slices. No worktree is created and there is no epic-branch — each
slice lands on its own. The lock (step 1) is held for one execute invocation and released at the
end here.

> **Merge Workflow (two landing styles).** Sequential mode supports **both** the `direct` and
> the `pull-request` + `Protected-main: yes` workflows; the profile's `## Merge Workflow`
> selects which per-slice landing s2–s4 use:
> - **`direct`** (default) — each slice is built directly on the trunk and committed on `main`
>   per slice (no branch, no PR). The between-slices halt is s4.
> - **`pull-request` + `Protected-main: yes`** — each slice is built on its own
>   `<slice-id>-<slug>` branch in the main checkout and landed via an **approved** PR: `s3`
>   opens the PR (slice → `Status: awaiting-approval`) and the run halts for the human's GitHub
>   approval; the next invocation's `s0` merges the approved PR, syncs the local trunk with the
>   remote, and continues to the next slice. This is the **"Freigabe ≠ Merge"** gate applied
>   once per slice.

<!-- craft:anchor s0 -->
### s0 — Resume a mid-landing slice (protected-main workflow only)

Only under `Merge → Type: pull-request` + `Protected-main: yes`; the `direct` workflow lands
each slice synchronously in `s3` and never reaches this state, so skip s0 for `direct`.

Check whether any slice A6 resolved to a plan (`STATE=plan` — the epic's entries are read through
`scripts/epic-entry-link.sh`, never here) has `Status: awaiting-approval` — a PR opened by a prior invocation's `s3`,
not yet merged. If none,
skip to s1 (a fresh run, or the `direct` workflow). If one exists, it is the **mid-landing
slice** — complete its landing before starting any new slice by delegating to `/craft:commit`
(its **second invocation**, since the slice is `awaiting-approval`). `/craft:commit` reads the PR
and:

- **Approved → merged** — it runs `gh pr merge`, then its Step 7 syncs the local trunk with the
  remote and drops the local plan copy (*Plans and the trunk under protected main* — the merged PR
  already removed a tracked plan from the trunk), and deletes the slice branch. The
  slice is now **landed** and the working tree is back on the synced trunk. Continue to s1.
- **Merged, but Step 7 stopped** (`/craft:commit` surfaced a `plan-landing.sh` `ERROR=`) — the slice
  is not landed locally: it stays `awaiting-approval` on its branch. Surface the error, release the
  lock (step 1) and stop; once the cause is cleared, a re-run of
  `/craft:execute <epic-NNN>` retries through `s0`. Do **not** continue to s1.
- **Not yet approved** (`reviewDecision` not `APPROVED`, PR still `OPEN`) — `/craft:commit`
  changes nothing and reports it. Release the lock (step 1) and
  re-emit the awaiting-approval halt (see Output Format): the human approves on GitHub, then
  re-runs `/craft:execute <epic-NNN>`. Do **not** start the next slice.
- **PR closed unmerged** — surface `/craft:commit`'s message, release the lock, and stop; the
  slice stays `awaiting-approval` for the human to resolve on GitHub.

<!-- craft:anchor s1 -->
### s1 — Resolve the order and the next runnable slice

Take the slices A6 resolved the epic's `## Slice Decomposition` to and each slice plan's `Depends-On:` (A6 validated the
DAG is acyclic). Topologically sort. Then take the step-1c lines — after s0 has landed a slice, run
the helper once more with the same arguments (that slice's plan is gone and its archive makes it
`ACTION=skip`; the tree is back on the trunk), and act on it exactly as step 1c does — a conflict or a
helper that cannot run aborts, and the abort names the slice s0 has already landed. An autopilot run does the same
after every slice a3 lands (a4):

- A line is `ACTION=held` → a human holds that slice at `paused` / `blocked`. Stop: release the lock
  and route it to `/craft:continue` / `/craft:unblock`; the human re-runs `/craft:execute <epic-NNN>`
  afterwards.
- A line is `ACTION=resume` → that slice is the **next slice**, whatever its place in the order: an
  earlier invocation started it and stopped mid-slice.
- Otherwise the **next slice** is the first, in that order, whose line is `ACTION=create` and whose
  `Depends-On:` are all landed. `ACTION=skip` means landed (plan removed, archived under
  `.claude/project/slices/`).
  If every slice is landed → go to **s5**.

In the topological sort, slices with no order between them keep decomposition order — the order the briefing prints
(`scripts/autopilot-briefing.sh` sorts the same way).

<!-- craft:anchor s2 -->
### s2 — Build the one slice in the main checkout

Build **only that single slice** through Phase 4–8 in the main checkout. By its step-1c line:

- **`ACTION=resume`** — create nothing. The slice's work is already where an earlier invocation
  left it: on the trunk (`direct`) or on its `BRANCH=`, which is checked out (`pull-request` +
  `Protected-main: yes` — step 1c's `wrong_branch` guarantees it). Resume at the plan's `Status:`,
  routed as `/craft:continue` Step 3 routes that status; a `committing` slice goes straight to s3.
  Never restart Phase 4.
- **`ACTION=create`** — **where** it is built depends on the Merge Workflow:
  - **`direct`** — build directly on the trunk (the `direct` workflow commits per slice on `main`
    in s3 — no branch, so no branch→`main` gap).
  - **`pull-request` + `Protected-main: yes`** — first create the slice branch off the trunk, so
    `s3`'s `/craft:commit` has a branch to open the PR from (a direct trunk commit is rejected by
    `/craft:commit`'s A6):

    ```
    git checkout -b <BRANCH>
    ```

    `BRANCH=` already follows the `Branch name pattern`. The branch does not exist yet — a
    leftover one is step 1c's `branch_exists` conflict — so this never overwrites a branch.

Then, on whichever line was set up above:

<!-- craft:choice none -->
- **Delegate Phase 4–8** to the per-phase commands (`/craft:build → /craft:test → /craft:recap
  → /craft:review`; Phase 7 skipped when `rules.md` drops it). Execute drives the phases without
  a per-phase re-invocation, but the human touchpoints CRAFT already requires (the Phase-5
  `[W]/[B]/[U]` exercise, any review escalation) still halt the run — surface them directly; you
  are present; never fabricate them.
- **A review loop-back is not a stop.** When the human routes a finding back to Phase 4 in
  `/craft:review` (its Step 8 leaves the slice at `Status: implementing`), keep driving:
  `/craft:build` → … → `/craft:review` again, then s3. The route is the human's decision, already
  made, and the human is present.
- **Mid-slice hard stop** (a `[B]` → `/craft:debug`, a Heavy+rethink finding the human leaves
  pending, a build early-stop) reaches neither s4 nor s5, so **release the lock** (step 1)
  and stop — otherwise the resume re-run trips A4. The slice's
  uncommitted work stays on the trunk (`direct`) or on its `<slice-id>-<slug>` branch
  (`pull-request` + `Protected-main: yes`); the human resolves the slice, then re-runs
  `/craft:execute <epic-NNN>`, whose step 1c finds it as `ACTION=resume`.

When the slice clears Phase 8 (`Status: committing`), go to s3.

<!-- craft:anchor s3 -->
### s3 — Land the slice (per slice)

Land via `/craft:commit` — its A1 targets the single plan at `Status: committing`, so the
coexisting epic + sibling plans do not trip it. There is **no** epic-branch merge; each slice
lands on its own. The landing follows the Merge Workflow:

- **`direct`** — `/craft:commit` commits the per-slice work and its archive on `main` and closes the
  plan, leaving a clean tree (its Step 5b / Step 7); the slice is now **landed**. Continue to s4. This is the "commit per slice" of sequential mode.
- **`pull-request` + `Protected-main: yes`** — this is `/craft:commit`'s **first invocation**: it
  commits the sub-task work and the archive on the slice branch, opens the PR, sets the slice
  `Status: awaiting-approval`, and does **not** merge (the "Freigabe ≠ Merge" gate). The slice is
  **not yet landed** — it awaits the human's GitHub approval. Release the lock (step 1)
  and emit the awaiting-approval halt (see Output Format): the PR
  URL and the resume gesture — approve on GitHub, then re-run `/craft:execute <epic-NNN>`, whose
  `s0` merges it and continues. `/craft:commit` prints its own PR-opened block ending in a
  `/craft:commit` resume gesture; for a sequential-epic slice that gesture is **superseded** by
  execute's halt — surface only `/craft:execute <epic-NNN>` (a lone `/craft:commit` merge would
  land the slice but strand the epic loop). Do **not** fall through to s4.

<!-- craft:anchor s4 -->
### s4 — Halt between slices (or finish) — `direct` workflow

Reached only on the `direct` workflow (under `pull-request` + `Protected-main: yes`, s3 already
halted at the awaiting-approval PR gate, and the next invocation's s0 continues the epic — so s4
is not reached).

After the slice lands, consult s1's order: **if an unlanded slice remains**, stop — release the
lock and emit the sequential-landed block (see Output Format): the slice that landed, the next
runnable slice, and the resume gesture — review, then re-run `/craft:execute <epic-NNN>`. On the
re-run, s1 skips the landed slice and continues. **If no unlanded slice remains** (this was the
last), go straight to **s5** — do not emit a halt with a phantom "next slice". (This is the
"review halt between them" of `Epic Mode: sequential`.)

<!-- craft:anchor s5 -->
### s5 — Epic complete

Reached from s1 (every slice landed) or s4. Emit `Epic <epic-NNN> complete — all <N> slices
landed sequentially` (there is no epic-branch to merge; each slice already landed on `main` —
directly on `direct`, or via its own approved PR on `pull-request` + `Protected-main: yes`, with
the local trunk synced). Release the lock, and end with `Recommended next: /craft:commit` — it closes the epic: its
decisions, its archive and its plan (its Epic-close mode, D38). Under `pull-request` + `Protected-main: yes` that close
runs through a PR of its own (D39): the first run opens it, the human approves it on GitHub, the second run merges it —
so end with `Recommended next: /craft:commit` there too, the same line, since the mode says what comes next.

<!-- craft:anchor p1 -->
### P1 — Worktrees exist for every spawned slice

*(Worktree path only — in-place mode creates no worktrees; see P5.)*

`Bash` `git worktree list --porcelain` must show every slice-worktree created or reused this run (or, for succeeded slices that have been merged, the worktrees must still exist — cleanup happens at Phase 9 `/craft:archive`). A slice step 1c skipped needs no worktree.

Failure → *"⚠ Worktree accounting mismatch — expected `<list>`, found `<list>`. Run `/craft:worktree-status` and reconcile manually."*

<!-- craft:anchor p2 -->
### P2 — Slice plans have correct Status

Each succeeded slice's plan file has `Status: committing` (cleared review) — on the worktree path the worktree's copy, and the main checkout's too once step 6 read it back (a slice listed there as **plan not read back** is the one exception); each stopped slice has `Status: paused` with the Pause Note filled, **or** `Status: blocked` with the `## Blocker` section filled (a slice that escalated on `awaiting-block-decision`), **or** — for a slice stopped on `awaiting-rethink-decision` — the plan status `/craft:review` → Subagent Mode leaves it at, with open lines in `## Review Findings`. No slice is left with `Status: implementing` — except, in an autopilot run, a
slice the budget guard stopped (`reason=budget`): it stays at the execution status it stopped at, which the re-run
resumes, and P7 checks it. In **in-place** mode the single slice ends at `Status: awaiting-release` (Phase 4 done, halted before Phase 5).

Failure → *"⚠ Slice `<id>` has Status `<X>` after execute — should be `<expected>`. Inspect `<path>`."*

<!-- craft:anchor p3 -->
### P3 — Epic-branch merge commits match succeeded slices

For an epic target: `Bash` `git -C <epic-worktree> log --merges --first-parent` must list one merge commit per succeeded slice. For a lone slice: skip.

Failure → *"⚠ Epic-branch is missing merge commits for slices: `<list>`. Re-running `/craft:execute` will retry."*

<!-- craft:anchor p4 -->
### P4 — Lock released

Only when this invocation took the lock (step 1) — an abort in A4 or at step 1's refusal leaves another run's lock as it
is. After the command returns, `bash "${CLAUDE_PLUGIN_ROOT}/scripts/execute-lock.sh" check --project "<project-root>"`
must report `LOCK=released`.

Failure → *"⚠ Execute lock not released (`LOCK=<state>`, `REASON=<reason>`). The next `/craft:execute` run in this
Claude Code session asks you whether this run has ended; from another process, release it with"* — followed by A4's `release --force` command,
printed the way A4 prints it: its own top-level code block.

<!-- craft:anchor p5 -->
### P5 — In-place slice halted correctly (in-place mode only)

For an in-place run: `Bash` `git branch --show-current` is the slice branch,
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/tree-dirt-state.sh"` reports `DIRTY=yes` (the slice's uncommitted changes), the slice plan
`Status:` is `awaiting-release`, and no worktree exists for this slice
(`bash "${CLAUDE_PLUGIN_ROOT}/scripts/worktree-kinds.sh"` reports `CRAFT_COUNT=0` — a worktree on no slice or
epic branch does not count, slice-078).

Failure → *"⚠ In-place run did not halt cleanly — expected the slice branch checked out with
uncommitted changes and `Status: awaiting-release`. Inspect `git status` and the slice
plan."*

<!-- craft:anchor p6 -->
### P6 — Sequential epic landed cleanly (sequential mode only)

For a sequential epic run: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/worktree-kinds.sh"` reports `CRAFT_COUNT=0`
(no worktree created; one on no slice or epic branch does not count) and there is no epic-branch; and the run ended in one of these states,
per the Merge Workflow:

- **`direct`** — the slice handled this invocation is **landed** (plan archived under
  `.claude/project/slices/`, its per-slice commit(s) on `main`) or halted mid-flight with its
  plan `Status:` reflecting where it stopped (a slice resumed via step 1c counts as handled); the run
  ended at a between-slices halt (s4), at epic-complete (s5), or at s1's stop on a held slice (its plan
  untouched, nothing built), with the current branch on the trunk.
- **`pull-request` + `Protected-main: yes`** — the run ended at a per-slice awaiting-approval halt
  (exactly one epic slice has `Status: awaiting-approval`, the checkout is on that slice's
  `<slice-id>-<slug>` branch, and its PR is open), at a mid-slice hard stop or s1's stop on a held
  slice (the checkout on that slice's branch, its plan `Status:` reflecting where it stopped), **or** at
  epic-complete (every slice archived under `.claude/project/slices/` via a merged PR, the
  current branch is the synced trunk, and no `<slice-id>-<slug>` branches or `awaiting-approval`
  plans remain).

Failure → *"⚠ Sequential epic run in an unexpected state — expected no worktrees/epic-branch
and the current slice landed, cleanly-halted, or awaiting-approval on its PR branch. Inspect
`git log`, `git branch`, the slice plans, and `.claude/project/slices/`."*

<!-- craft:anchor p7 -->
### P7 — Autopilot run ended cleanly (autopilot run only)

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/worktree-kinds.sh"` reports `CRAFT_COUNT=0` (a worktree on no slice or epic
branch does not count); the trunk points where it pointed before the run, unless
a5 merged on the human's yes; the epic plan's `## Autopilot Log` and the epic branch agree **in both directions** —
every `✓` on a slice-ID names a slice whose archive exists and whose `Slice:` commits are on the epic branch (`git log <epic-branch>
--grep "Slice: <slice-id>"`), and every slice landed in this invocation has its `✓` line, ending in a `Δ five_hour` field;
every `▶ slice` line this invocation wrote ends in the `before` gate's `LOG_FIELD`; and the run ended
at a `⛔` stop (the checkout on the epic branch, the stopped slice's plan at the status it stopped at), at ap step 0's
or the plan gate's `[N]`, or at a5. When **ap** ran in this invocation: `.next-id` lies past every ID its `planning` line allocated, every `planned from
entry` line this invocation wrote names a plan that `epic-entry-link.sh resolve` reports `STATE=plan` or `landed`, and a slice was built only
after a `plan gate approved` line that `plan-gate-state.sh` reads as covering every pipeline plan (`RESULT=clear`).
When **4b** ran: every `plan review round <n>` log line has its `### Round <n>` in `## Plan Review`, the `auto` rounds
after the last `first` round number at most two, and no `ARCH_MALFORMED` line `plan-gate-state.sh` reports lies in a
round this invocation wrote (an older one the gate already showed the human).

Failure → *"⚠ Autopilot run in an unexpected state — inspect `git log <epic-branch>`, the trunk, `## Autopilot Log`
and the slice plans."*

<!-- craft:anchor output-format -->
## Output Format

Epic, all slices succeeded:

```
✓ Epic <epic-NNN> ready for review
   Slices merged into epic-<NNN>-<slug>: <N>
     - slice-<id> — <title> (Phase 8 cleared, <H> heavy / <L> light findings, all in-phase fixes applied)
     - …
   [Re-run: <R> worktree(s) reused, <S> slice(s) skipped — merged by an earlier run]

   Inspect:   /craft:checkout epic-<NNN>     (merged tree, full epic view)
              /craft:checkout slice-<id>     (per-slice worktree)

   Then:      /craft:commit                  (merges epic-<NNN>-<slug> → main with --no-ff)
```

Epic, partial:

```
⚠ Epic <epic-NNN> partially complete

   Merged into epic-<NNN>-<slug>: <N>
     - <list>
   [Re-run: <R> worktree(s) reused, <S> slice(s) skipped — merged by an earlier run]

   Stopped:
     - slice-<id> — Handoff: "<reason from .craft/handoff.md>"  (worktree: <path>)
     - slice-<id> — Failure: <one-line subagent error>          (worktree: <path>)

   Resolve the stopped slices (typically /craft:continue inside the worktree; a slice whose
   marker is awaiting-block-decision is blocked and resolves via /craft:unblock)
   then re-run /craft:execute <epic-NNN> to pick up.
```

Lone slice succeeded:

```
✓ Slice <slice-NNN> ready for review
   Branch: <slice-NNN>-<slug>      (in worktree: <path>)
   Findings: <H> heavy / <L> light, all in-phase fixes applied.

   Inspect:   /craft:checkout <slice-NNN>
   Then:      /craft:commit         (merges <slice-NNN>-<slug> → main with --no-ff)
```

In-place slice halted for review:

```
✓ Slice <slice-NNN> built in place — halted before Phase 5 for your IDE review
   Branch: <slice-NNN>-<slug>   (in the main checkout; changes uncommitted)

   Review the raw diff in your IDE, then release:
   /craft:release <slice-NNN>    (resumes into Phase 5 → … → /craft:commit)
```

<!-- craft:anchor output-sequential -->
#### Output Format (continued) — Sequential epic

Sequential epic — slice landed, review halt before the next (`direct` workflow):

```
✓ Slice <slice-NNN> landed (sequential epic <epic-NNN>) — committed per slice
   Next runnable: slice-<MMM> "<title>"
   Review what landed, then continue:
   /craft:execute <epic-NNN>    (resumes at the next runnable slice)
```

Sequential epic — PR opened, awaiting approval (`pull-request` + `Protected-main: yes`):

```
⏸ Slice <slice-NNN> "<title>" (sequential epic <epic-NNN>) — PR opened, awaiting your GitHub approval
   PR:     <url>   (#N)
   Branch: <slice-NNN>-<slug> → <trunk>   (main NOT merged yet)
   Approve the PR on GitHub (a real review), then continue the epic:
   /craft:execute <epic-NNN>    (s0 merges this slice, then builds the next)
```

Sequential epic — stopped on a held slice (s1):

```
⏸ Sequential epic <epic-NNN> — slice-<id> is held at <paused | blocked>; nothing was built
   Resolve it:  /craft:continue <slice-id>   (paused)   ·   /craft:unblock <slice-id>   (blocked)
   Then:        /craft:execute <epic-NNN>
```

Sequential epic — complete:

```
✓ Epic <epic-NNN> complete — all <N> slices landed sequentially
   (no epic-branch; each slice already landed on main)

   Recommended next: /craft:prime to refresh, or /craft:plan for the next epic.
```

<!-- craft:anchor output-autopilot -->
#### Output Format (continued) — Autopilot

<!-- craft:choice none -->

Autopilot — plan gate (ap):

```
▶ Autopilot plan gate — epic-<NNN> "<title>": <k> slice(s) planned by agents, awaiting your approval
   slice-<a> "<title>" — <## Goal sentence>
      Trigger: <one line>   Effect: <one line>   Test: <one line>
      Sub-tasks: <n>   Depends-On: <ids or none>   Checks: <n verify checks>
      NEEDS-HUMAN: <the question, as written>          (only when open)
      ⚠ <failed check>                                 (only when one failed)
   …
   ⛔ slice-<NNN> (entry `<entry>`) could not be planned: <reason>   (only for a failed entry — its reserved ID)
   Plan review: <ARCH_ROUNDS> round(s), <ARCH_AUTO_LEFT> autonomous revision(s) left   (or: ⚠ the plan review did not run)
      P<n>-<k> · <slice-ids> · <kind> · <revise|note> · <text>   (every open finding — they do not withhold [Y])
      ⚠ unreadable plan-review line <n> — correct it by hand in `## Plan Review`; autonomous revision stays off until then
   How the run will go: <the briefing block, as `scripts/autopilot-briefing.sh` prints it — or one ⚠ line if it failed>
   [Y] approve and run   [R] <slice-id>[, …] — <note>: revise these   [N] stop, keep the plans
   ([Y] is offered only when no check, entry or NEEDS-HUMAN above is open or failed — plan-review findings do not withhold it.)
   <the cache guard's LINE=, verbatim — the block's last line>
```

Autopilot — briefing (a1):

The block is printed by `scripts/autopilot-briefing.sh` (a1, in `commands/execute.md`) and relayed **unchanged**; its header is the one place
that defines the lines — this file restates none of them, the way *Autopilot — epic complete* leaves its block to
`scripts/epic-digest.sh`. The plan gate's *How the run will go* is the same output.

Autopilot — stopped (a2):

```
⛔ Autopilot stopped at slice-<id> "<title>" — <status | budget>
   <the plan's ## Blocker, as written — only for a blocked slice>
   <what you do, from the marker or the plan — in this checkout, no /craft:checkout; for budget: the REASON, then
    when to re-run — after <the reset time it names> | now (no usage reading) | after wiring the tap | after fixing <what failed>>
   Landed so far on <epic-branch>: <N> of <M>
   Then:   /craft:execute epic-<NNN> --autopilot    (resumes this slice)
   <the cache guard's LINE=, verbatim>
```

Autopilot — stopped after a landed slice (a4: budget, or re-run state):

```
⛔ Autopilot stopped after slice-<id> "<title>" landed — <budget | re-run state>
   <budget: the REASON, then when to re-run, as above · re-run state: each conflict with step 1c's fix for its REASON>
   Landed so far on <epic-branch>: <N> of <M>
   Then:   /craft:execute epic-<NNN> --autopilot    (resumes the run)
   <the cache guard's LINE=, verbatim>
```

<!-- craft:choice none -->

Autopilot — epic complete (a5): the stdout of `scripts/epic-digest.sh`, relayed unchanged — its header defines the
block, so it is not restated here — followed by a5's merge question:

```
<epic-digest.sh's output, every line as printed>
Merge <epic-branch> into <trunk>?   [Y] yes   [N] no
<the cache guard's LINE=, verbatim>
```

<!-- craft:anchor output-stops -->
#### Output Format (continued) — Aborted and review checkpoint

Aborted:

```
Execute aborted — <reason>. No worktrees created.
```

Aborted — step 1c found a state it will not build on:

```
Execute aborted — step 1c found a state this run will not create over or overwrite. Nothing else was changed.
   slice-<id> — <REASON>   (<BRANCH> · <WORKTREE>)
   [run: <RESULT_REASON>]
   [helper: could not read the run state — <exit code / missing RESULT=>]
   [already landed by s0 before this abort: slice-<id> (PR #N merged, trunk synced)]

   Fix: <the reason's fix from step 1c>
   Then: /craft:execute <target>
```

Review checkpoint reached:

```
⏸ Review checkpoint after slice-<id> (from epic-<NNN>'s ## Review Checkpoints)

   Inspect:   /craft:checkout <slice-id>
   Continue:  /craft:execute <epic-NNN>   (resumes after merging slice-<id>)
```

<!-- craft:anchor error-handling -->
## Error Handling

<!-- craft:choice none -->

| Situation | Behavior |
|---|---|
| A3 fails (dirty tree / not on main) | Abort. Do not stash automatically. |
| In-place (i1): slice branch already exists | Abort cleanly; hint to `/craft:release` the prior run or delete the stale branch. Never force-overwrite. |
| Step 1c: `RESULT=conflict` (a leftover branch, worktree or path; a dirty tree or wrong branch no open slice accounts for) | Abort before any write; list the conflict lines with the reason's fix. Never overwrite, prune or delete. |
| Step 1c: the helper cannot run | Abort the same way — never treat it as a fresh run. |
| Sequential protected-main (s0): PR not yet approved on re-run | s0 reports it; release the lock and re-emit the awaiting-approval halt. The human approves on GitHub, then re-runs `/craft:execute <epic-NNN>`. |
| Sequential protected-main (s0): PR closed unmerged | Surface the message, release the lock, stop. The slice stays `awaiting-approval` for the human to resolve on GitHub. |
| A4 stops (lock held by another live process, or unreadable) | Abort with the owner, target and reason, plus the copy-ready `execute-lock.sh release --force` line; only the human runs it, and only when no run is active. The lock file is never removed. |
| A4 `confirm` (lock held by this session) not answered `[N]` | Abort: a run from this session is still working — re-run once it has ended and answer `[N]`. No `--force` line, and nothing is released. |
| A6 fails (cycle / missing dep) | Abort. Name the cycle or missing slice. |
| `git worktree add` fails despite step 1c (the state changed since, e.g. a concurrent manual `git worktree add`) | Abort the affected slice cleanly; other slices may still proceed. List the collision in the final output. |
| Subagent crashes mid-Phase | Treat as Failure (step 7). Continue with other independent slices. |
| Slice's `/craft:review` blocks with Heavy + needs-rethinking | Treat as Handoff. The slice's worktree is intact for `/craft:checkout`. |

<!-- craft:anchor error-handling-more -->
#### Error Handling (continued)

<!-- craft:choice none -->

| Situation | Behavior |
|---|---|
| User interrupts (signal, `/craft:pause`) | Drop into pause: <!-- craft:writes status=paused --> pause every slice whose `slice-builder` is still running (not yet collected as Success, Handoff, Held or Failure) and that is not `blocked` — `Status: paused` with the pause record (`skills/workflow/SKILL.md` → **Pause record**) and a Pause Note — in the plan copy that slice is built from: the slice worktree's in parallel mode, the main checkout's in in-place and sequential mode. Slices already stopped keep their plan and marker untouched. Release the lock, stop. |
| P1–P4 fail | Warn loudly. The user reconciles manually. Do not retry automatically. |
| Autopilot (a0): background tasks not disabled, or the checkout is on neither the epic branch nor a clean trunk | Stop before anything is created — a0 runs before the lock, so none is held — with the launch command or the branch to fix (for a dirty trunk while a slice is in flight: `git checkout <epic-branch>`, a0 item 3). |
| Autopilot (ap): `plan-gate-state.sh` cannot run, `.next-id` is not an integer, or the second A6 after `[Y]` rejects | Stop `⛔` and release the lock; nothing is built. The gate is never assumed passed. |
| Autopilot (ap): a planner returns `FAILED`, returns nothing, or its entry cannot be linked | The entry is *failed*: logged `⛔`, its ID stays reserved, and the gate lists it and withholds `[Y]` — `[R]` re-plans it, `[N]` leaves it to the human. A link that failed leaves its written plan behind unlinked: the next run reports it as an `ORPHAN` (ap step 0) — link it by hand or `/craft:abort` it. |
| Autopilot (ap 4b): `plan-architect` returns no `RESULT` line twice | Log `⛔ · <epic-id> · plan review failed`; the gate shows that the review did not run and still offers `[Y]` when nothing else withholds it — the human decides whether to run without it. |
| Autopilot (ap): active plans no entry links while entries are unplanned | Step 0 asks before any planner runs: `[P]` plan anyway, `[N]` stop and link or abort them first. The master never decides that a plan refines an entry. |
| Autopilot (a2): a spawn came back in the background | Wait for that builder's report, then stop the run (`⛔`); start nothing else. |
| Autopilot: the human presses Esc during a spawn | The exception to the interrupt row above: the run ends where it was, and nothing is paused or rewritten for it — a paused slice would be `held` and need a `/craft:continue` before the re-run, where a slice left at its execution status simply resumes: the slice plan keeps the status the builder last wrote and the lock stays held — a re-run from the same Claude Code session finds it `DECISION=confirm` (`REASON=own_process`) and A4 asks whether the run ended — it did, so answer `[N]` — from another one A4 names it; re-run `/craft:execute epic-<NNN> --autopilot`; step 1c reads the slice as `ACTION=resume`. |
| Autopilot (a5): the merge into the trunk conflicts, or the push / `gh pr create` fails | Stop; surface it, log and check its `⛔` line, then release the lock (a5). Never resolve a conflict; the epic branch is intact, the checkout stays on the trunk mid-merge — `git merge --abort` and re-run, or resolve, commit and log `■` through the log helper's call a5 prints (a5). |
| Autopilot (a5): `epic-digest.sh` reports `ERROR=` | Stop `⛔` and release the lock before anything is asked; the `ERROR=` names the slice, archive or section to fix. Never write the digest by hand instead. |
| Autopilot (a5): the session ends before the merge question is answered | Nothing more is written — no `■` line, the lock stays held. A re-run asks again and takes the lock over (a5, *No answer is no answer*). |
