# Slice 106 — secrets-guard

> Completed: 2026-12-13
> Commits: ce085a9..b3dadfb (direct on main) · roadmap F11 · follow-up slices: F13 (masking), F14 (dev access)

## What

No CRAFT agent can read a secret file any more, neither the main session nor a subagent. The PreToolUse hook
`hooks/secrets-guard.sh` denies a Read, a Grep, a Bash or an MCP tool call that would put the bytes of a `.env`, a
private key, an `auth.json`, a `.netrc` or a token-holding `.npmrc` into the context. It also denies:
- environment dumps (`env`, `printenv`, `ps eww`, …);
- recursive searches over a tree that holds a secret (`grep -r`, `rg`, `find -exec`, `xargs`);
- git commands that print a tracked secret (`git diff`, `git show`, `git log -p`, `git grep`).

The agent sees the reason, never a byte of the file. A project adds patterns and exceptions under rules.md →
`## Secret Files (optional)`. A project's exception never frees a file outside the project or its worktrees, so a
cloned repository cannot free the user's own keys.

## Why

A plugin cannot ship `permissions.deny` rules or sandbox settings, and only hooks reach the main session and every
subagent alike. The guard is fail-closed: it has a hooks.json entry of its own with `"onFailure": "block"`, and inside
it doubt means deny. It judges names, never content, except `.npmrc` / `.pypirc`, where a literal token decides. Glob
stays free because it returns names only, and is not even matched. Bash is judged in three stages: secret file
names, environment dumps and recursive reads. Review round 1 found real bypasses on normal paths: tracked secrets in
git output, MCP tools such as context-mode's `ctx_execute`, plain `rg`, ignored build directories, and slice
worktrees. They were closed in the same slice instead of being left as limits. Masking values that still slip
through is deferred to F13. Access to declared dev credentials is F14, its own slice. Only the human declares an
exception.

## Walk-through

An agent calls a tool, and Claude Code hands the PreToolUse event to `secrets-guard.sh`. The bash-3.2 wrapper checks for
`python3` and runs the embedded Python, which loads the default patterns plus `## Secret Files` (read through
`example-regions.sh`). Per tool:
- Read classifies the path, and a symlink's target too.
- Grep classifies the file, the glob's selection or every file of the tree (`git ls-files`, with an entry and time
  budget).
- Bash strips heredoc bodies (except a heredoc fed to a shell or an interpreter) and splits the command into segments,
  following `cd` and wrappers. It then checks dumps, recursive reads, interpreter code and existing secret files. A git
  command that prints content is re-run with `--name-only` and judged by the paths it names.
- An MCP tool's arguments are judged by key: a path like a Read, a command or shell code like Bash.

The result is a deny with a reason and the rule's tail, or a silent pass. Any error becomes a static deny, and a crash
blocks through `onFailure`. The marked rule sentence (Senior-Developer baseline plus the four agents) tells the agent
never to take a detour and to ask the human.

## Decisions

- **Cut (user, 2026-12-13):** this slice blocks before a read — F11 parts a, b, d, e, f. Masking of values that slip
  through (c) is its own follow-up, via PostToolUse `updatedToolOutput`; sub-task 8 adds it to the roadmap.
- **Mechanism: a hook, not permission rules.** *(Promoted to intent.md → Architectural Decisions: Secrets are enforced, not trusted.)* Verified against code.claude.com docs on 2026-12-13: a plugin manifest
  has no permissions / sandbox key, so CRAFT cannot ship `permissions.deny`; `Read(...)` deny rules reach Bash only for
  commands Claude Code can analyze (`cat`, `head`, `sed` …) — the docs say `grep -r` and scripts still read; the sandbox
  covers Bash only, not Read / Grep. A PreToolUse hook fires in subagents too (events carry `agent_id` /
  `agent_type`). Sources: docs/en/permissions.md (Read and Edit), docs/en/plugins/manifest-reference.md (fields),
  docs/en/hooks.md (PreToolUse decision control, Subagents, Timeouts and failure behavior), docs/en/sandboxing.md.
- **Fail-closed (user):** the secrets guard is its own `hooks.json` entry with `"onFailure": "block"` (Claude Code ≥
  2.1.295; without it a failed or timed-out PreToolUse hook does not block). Inside the script, doubt means deny. The
  read-only guard stays fail-open and untouched — B39 decides it separately. **Open, verify in build:** what a Claude
  Code older than 2.1.295 does with the unknown `onFailure` field (the docs are silent) — probe it or state it as a
  known limit.
- **Bash coverage, stages 1 + 2 + 3 (user).** Scripts that open files themselves are invisible to any hook — a named
  known limit, stated in the hook header and the baseline rule.
- **Scope: every project (user).** The default list applies wherever the plugin is enabled, onboarded or not; a
  project's rules.md only adds patterns or exceptions.
- **`.npmrc` / `.pypirc` by content:** blocked only when they hold a token; the hook reads them itself (the hook is not
  the agent) and never echoes what it read.
- **Tests (user):** harness plus headless probe as Phase-5 evidence.
- **Build (Phase 4): Glob stays free.** The plan listed Glob among the guarded tools; Glob returns paths, never
  content, and `ls` shows the same names, so denying it protects nothing. (Superseded in part by review R1-18:
  Glob is no longer matched at all; the hook never saw a Glob it would deny.)
- **Build: the default list, refined.** `id_*` would hit source files (`id_utils.py`), so the private-key names are
  listed (`id_rsa`, `id_dsa`, `id_ecdsa`, `id_ed25519`, `*_sk`); `*.pub` never matches. Added beyond the plan:
  `*.env`, `.envrc`, `*.p12`, `*.pfx`, `_netrc`, `.git-credentials` — common secret carriers. Matching is
  case-insensitive; a symlink is judged by its own path and its target; a directory is never a secret (a virtualenv
  called `.env/`).
- **Build: Bash stage 1 judges existing files only.** A word that merely mentions a secret name (`grep id_rsa docs/`,
  a commit message) is no read; a word naming an existing secret file is. Not judged: `>`/`>>` write targets, the
  destination of `cp` / `mv` / `install` (`cp .env.example .env` passes), metadata commands (ls, test, stat, wc, chmod,
  rm, ln …; git check-ignore / ls-files / status / rm / mv), and heredoc bodies (literal text the agent wrote) — except
  where an unquoted delimiter lets `$( … )` expand. A glob is expanded only as a whole word, as the shell does.
- **Build: Grep with a `glob`** walks every file the glob selects, ignored or not (ripgrep: a glob overrides the
  ignore logic); without a glob only files git does not ignore count. A glob that cannot match any secret name skips
  the walk. Walk budget 200,000 entries / 6 s, past it deny.
- **Build: the bash-4 scanner of `test-toolchain-check.sh` greps the embedded Python too** — the redirect operators
  are spelled with `AMP` instead of changing the shared harness.
- **Runtime evidence (Phase 4 probes, 2026-12-13, Claude Code 2.1.346, `--plugin-dir` = this working tree, started
  from the scratchpad):** (1) main session — Read `.env`, `cat .env`, Grep over the directory: all three denied with
  the guard's reason, `.env.example` read normally, canary hits in the transcript: 0; (2) subagent — a
  general-purpose subagent's Read of `.env` denied, canary hits: 0; (3) a copy of the plugin whose guard exits 1 —
  Claude Code: `hook error … failed; blocking because onFailure is "block"`, canary hits: 0.
- **Still open (known limit):** what a Claude Code older than 2.1.295 does with the unknown `onFailure` field — not
  probed (no older version installed). Without it the guard still denies by its own output; only a crashed guard
  would let a call through.
- **Found on the way, outside scope:** `scripts/test-pause-watch.sh` lines 400 / 411 are flaky (`cat … | grep -q`
  under `pipefail`, SIGPIPE) — recorded as roadmap **B46**, not fixed here.
- **Depends-On `[]`, no epic link:** no open slice and no epic entry existed (`epic-entry-link.sh candidates` →
  `CANDIDATE_COUNT=0`).
- **Review round 1 → loop-back to Phase 4** (2026-12-13) — 2 Heavy + needs-rethinking findings (R1-1 git content
  commands, R1-2 MCP tools) routed to Phase 4 and the fix cap (5) set aside for 15 local-edit findings sent back as one
  batch (R1-3 … R1-15, R1-18, R1-19); route chosen by the user. R1-16 (loader flags) and R1-17 (missing default
  carriers) are follow-ups.
- **Loop-back build (Phase 4, round 1 findings), decisions:**
  - Matcher `^(Read|Grep|Bash|mcp__.*)$`. A value with regex characters is an unanchored JavaScript regex
    (code.claude.com/docs/en/hooks.md → Matcher patterns, read 2026-12-13), hence the anchors. Plugin MCP tools are
    named `mcp__plugin_<plugin>_<server>__<tool>`, which `mcp__.*` covers.
  - MCP arguments are judged by key: `path` / `file` / `file_path` … like a Read (a directory like a Grep),
    `command` / `cmd` / `script` and shell `code` like Bash, other `code` by its string literals. An MCP tool that
    *writes* a secret-named path is denied too, and so is one that only *lists* a directory holding an unignored
    secret (review R2-9): conservative false positives, accepted and named in the header.
  - git probe: the same command re-run with `--name-only -z --no-ext-diff --no-textconv --no-relative`
    (`git grep -l -z`, its options first, since git grep stops reading options at the pattern). `--output` / `--ext-diff` /
    `--textconv` / `-O` / `--open-files-in-pager` and every `-c` were meant never to be passed on. Review R2-1 showed
    that filtering exact spellings let an abbreviation or a short cluster through, so the probe ran a program. Now a
    command carrying such an option (or an abbreviation, a cluster with `O`, `--exec-path`) is denied and never
    probed, and a harness case asserts that no marker file exists afterwards. Every probe also runs with
    `-c core.fsmonitor=false`. A probe that fails or times out (6 s) denies, except exit 1 of `git grep` with no
    match and of `git diff --exit-code` / `--no-index`. `git show` / `cat-file` of `<rev>:<path>` is judged by
    name, which covers a deleted secret's history. `add` / `restore` / `checkout` / `switch` / `reset` count as metadata.
  - A heredoc is judged by its reader: a shell's body as a command, an interpreter's by its string literals; any other
    reader's body stays literal text (commit messages).
  - Performance: `example-regions.sh` costs about 0.4 s on a large rules.md, so it runs only when the raw text has a
    `## Secret Files` heading. A call takes about 0.06 s in this repo (it was about 0.5 s).
  - node_modules is not walked: its `*.pem` / `*.key` are package fixtures and made every `grep -r .` in a JS repo deny.
  - Runtime evidence (headless probe 4, 2026-12-13, scratch copy, `--plugin-dir` working tree): `ctx_execute` with
    shell `cat .env` was denied (`secrets guard: .env is a secret file`), canary hits: 0.
- **Phase 5 [W] (user, 2026-12-13), follow-up F14:** the demo held; the user asked for a narrow dev-access exception
  (credentials of a declared test system, never live). It is not built here; it is its own slice. The concept: a
  dedicated file, a rules.md declaration with a `Production-Hosts:` tripwire, and the human approving each read through
  the hook's `ask`. It lives in `.claude/project/design/dev-access.md` (roadmap row 1, F14).

## Review

Three Phase-8 rounds: round 1 (19 findings, two Heavy + needs-rethinking: git content and MCP tools) looped back to Phase 4; round 2 (1 Heavy: the git probe could run a program the command named) and round 3 (1 Heavy: `git grep <rev>` over a tracked root secret) were fixed in-phase, the fix cap waived by the user. The full record stayed in the slice plan.

## Commits

- `ce085a9` — docs(pages): document the secrets guard
- `5358143` — feat(hooks): add the secrets guard (F11)
- `346a2d6` — docs(roadmap): ship F11, add F14 dev access
- `b3dadfb` — chore(plans): bump slice counter to 107 and epic counter to 9

## Follow-ups

- R1-16 Light · Rethink · loader flags that never print the file are denied (`node --env-file=.env`, `docker run --env-file=.env`, `dotenv -e .env`), while the shipped stack-ts pack recommends `node --env-file=.env` (skills/stack-ts/references/project-patterns.md:225); decide whether a loader flag counts as a read or align the pack
- R1-17 Light · Rethink · common credential carriers are missing from the defaults (`~/.aws/credentials`, `~/.docker/config.json`, `~/.kube/config`, `*.p8`, `*.ppk`, `*.jks` / `*.keystore`, `.dev.vars`, `*.tfvars` / `*.tfstate`, `.htpasswd`); a scope decision on the list
- R3-2 Light · Local · regression of R2-5: `cd` follows a target that does not exist, but a failing `cd` leaves the shell where it was, so `cd nowhere; cat .env`, `cd nowhere || cat .env`, `pushd nowhere; …` and `cd -` judge later words against the wrong directory; keep the old cwd as a base too
- R3-3 Light · Local · reopens R2-8: `tokenize()` turns every backtick into a space, so a template literal in a Bash `node -e '…'` is never seen, and backticks inside single quotes run as commands (`git commit -m 'never run \`grep -rn K .\`'` denied); make backtick handling quote-aware
- R3-8 Light · Local · wrappers outside `WRAPPERS` hide stage 3 and the git probe (`timeout 5 grep -rn K .`, `nice -n 5 …`, `stdbuf -oL …`, `timeout 10 git diff`; not introduced in round 2); add them, skipping their option values and `timeout`'s duration
- R3-10 Light · Local · a deny reason for a glued substitution quotes the internal placeholder (`${CRAFT_UNKNOWN_PREFIX}/.env`) instead of the agent's word

## How (Diagram)

```mermaid
flowchart LR
    A[Agent tool call<br/>main or subagent] --> H[secrets-guard.sh<br/>bash 3.2 wrapper]
    H -->|no python3 / crash| D[deny]
    H --> P[python3 -I<br/>defaults + rules.md Secret Files]
    P --> T{tool}
    T -->|Read| R[path + realpath]
    T -->|Grep| G[file / glob / tree walk]
    T -->|Bash| B[names · env dumps · recursive reads · git paths]
    T -->|mcp__*| C[path / command / code arguments]
    T -->|other| OK[pass silently]
    R --> V{secret?}
    G --> V
    B --> V
    C --> V
    V -->|yes or doubt| D
    V -->|no| OK
    D --> M[reason + ask the human]
```
