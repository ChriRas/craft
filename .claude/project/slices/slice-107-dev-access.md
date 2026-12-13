# Slice 107 — dev-access

> Completed: 2026-12-14
> Commits: 494d25d..fa155c9 (direct on main) · roadmap F14 · builds on slice-106 (F11) · follow-up slice: F15 (onboarding and the question after an update)

## What

CRAFT agents can now read and use the credentials of a test system, and only there: a dev file the human declared in
`rules.md` → `## Dev Access (optional)`, whose header names a test environment and its hosts, and only after the human
approved the Read with a click. The prompt comes in the chat language. With `remember=always` in the header one approval
lasts until the file's content changes. Every other route to the file, and every other secret, stays denied.

## Why

- A hook cannot tell from a value whether it belongs to a test system or to production, so the secret patterns are not
  loosened; one narrow exception opens instead, resting on keys the agent cannot set itself: the human's click (a probe
  showed no allow rule and no permission mode lifts a hook's `ask`), the content hash as the memory of an approval
  (forging it needs the file's content), and checks where doubt means deny.
- The user promises employers that secrets never reach the agent (intent.md, F11); test credentials the agent needs for
  a login or an API call must not break that promise for live systems — hence the required `Production-Hosts:`
  tripwire and the test-environment header.

## Walk-through

The agent calls Read on a declared dev file. The PreToolUse guard recognises the declaration and runs its checks: a
trusted declaration (example regions judged), a readable `Production-Hosts:` line (required; `none` when no live system
exists), a path inside the project with no symlink on it, a git repository that ignores and does not track it, the
header, the environment, its hosts against Production-Hosts, and every host a value or comment names. A failed check
denies naming it. A `remember=always` file whose hash is recorded gets no decision from the guard, so the Read runs
through the normal permission flow. Otherwise the guard answers `ask`, its reason in the chat language. After the click
the Read runs, and for `remember=always` the PostToolUse hook `dev-access-approve.sh` records the sha256 in
`.craft/dev-access-approved`. Headless, nobody can click, so the Read is denied — unless the file is remembered.

## Decisions

- **The trigger is the Read tool only (user)** — a Bash `cat`, Grep, rg or MCP read of a dev file stays denied, and the
  dev file is a secret for every tool even when its name matches no default pattern. *Why not* Bash too: a command line
  cannot be judged as precisely as one Read of one path.
- **`ask`, never `allow` (user)** — the human's click is the last key. *Why not* allow: the agent can edit rules.md and
  the header, it cannot forge the prompt's approval.
- **Format A (user)** — one `.env`-style file per environment, header
  `# craft:dev-access environment=<local|development|staging|test> hosts=<host[:port],…>`, then `KEY=value` lines; the
  dev environments are bound (`--defaults` `DEV_ENV=`, header, template, docs DE/EN). *Why not* placeholders filled in
  by a wrapper: later work, they serve curl, not a browser login through a tool.
- **Two declarations, both required** — rules.md names the file, the header names environment and hosts; a file only one
  of them knows is denied.
- **The host check reads every host a file names** — each host of every URL authority (scheme-relative, multi-host,
  userinfo skipped), the value of a key ending in HOST, HOSTS, HOSTNAME, DOMAIN, SERVER, SERVERS, ENDPOINT or ADDR,
  `${KEY}` resolved, commented `KEY=value` lines; a URL in a prose comment is checked against Production-Hosts only, so a
  doc link does not deny the file. Known limit: a bare host under any other key is not seen — the prompt names the
  header's hosts.
- **`Production-Hosts:` is required (user, review round 3)** — a missing, misnamed or unreadable production line turns
  dev access off. *Why not* guess more spellings: three review rounds each found a new one that dropped the tripwire
  silently; requiring the line closes the class.
- **The prompt's reason in the chat language (user, Phase 5)** — the profile's `Chat:`, else Claude Code's `language`
  setting (managed > local > project > user), else the OS language, else English; deny reasons, read by the agent, stay
  English.
- **`remember=always`, valid until the content changes (user, Phase 5)** — opt-in per file in its header; the PostToolUse
  hook `dev-access-approve.sh` (its own `hooks.json` entry, never blocking, fail-open) records the sha256 after an
  approved Read and re-runs every check before it does. A remembered Read gets no decision (not `allow`), so deny rules
  still apply. Consequence, named in the prompt: one approval also covers later sessions, subagents and headless or
  autopilot runs.
- **Onboarding and the question after an update are F15 (user)** — planned next; a project is asked when its rules.md
  lacks the section, not by a version compare.
- **Probe (Claude Code 2.1.346, 2026-12-13)** — a hook `ask` is never turned into an allow by `--allowedTools`, an
  exact-path allow rule, bypassPermissions, acceptEdits or auto; headless it is a deny; a subagent's Read is judged
  alike. Table in `.claude/project/design/dev-access.md`.
- **Promoted to intent.md [I]** — dev access is the one exception to "Secrets are enforced, not trusted".

## Review

Four Phase-8 rounds, all fixed in-phase: round 1 (13 findings; Heavy: the tripwire dropped bold or URL entries, the host
check missed PGHOST / DB_SERVER / `//host` / multi-host URLs), round 2 (Heavy: tripwire spellings, a backticked
declaration dropped by the prose filter, comment lines unchecked), round 3, the cap round (Heavy: the bold strip ate the
`*` wildcard, hyphenated production names) — closed by the user's decision to require the Production-Hosts line, with
one extra round granted — and round 4 (Heavy: a qualified production line, escaped quotes hiding a URL). Round 4's fixes
are shown by harness cases only; no later round reviewed them. Fix cap waived by the user in rounds 1 and 3.

## Commits

- `494d25d` — feat(hooks): dev access for declared test credentials (F14)
- `7069de1` — docs(pages): document dev access
- `521ee67` — docs(roadmap): ship F14, add F15
- `f15b39f` — chore(plans): bump slice counter to 108
- `fa155c9` — docs(intent): dev access is the one exception to the secrets guard

## Follow-ups

- R1-5 Light · Rethink · `git -C <dir>` is not followed like `cd` (diff --no-index, hash-object), and `git cat-file -p <oid>` is not judged — pre-existing since slice-106, the Bash judge's design
- R3-9 Light · Local · a prose line starting with Production or Live and holding a colon turns dev access off — known limit: fails closed and names the line; the template says such prose holds no colon
- R4-3 Light · Local · a prose comment carrying a credential URL (`# DATABASE_URL: postgres://u:p@other-live/…`, colon form) is checked against Production-Hosts only
- R4-4 Light · Local · a reference inside a longer value (`postgres://u:p@${DB_HOST}:5432/app`) is denied on `$` — a false deny, fail-closed
- R4-5 Light · Local · IDN: Python's IDNA2003 codec maps deviation characters (`straße` → `strasse`) unlike IDNA2008 punycode, a wildcard in a non-ASCII label matches nothing, a codec failure stays raw

## How (Diagram)

```mermaid
flowchart TD
  R[Agent: Read of a dev file] --> G{secrets-guard: declared in rules.md?}
  G -->|no| S[a secret file → deny]
  G -->|yes| C{every check passes?}
  C -->|no| D[deny, naming the failed check]
  C -->|yes| M{remember=always and hash recorded?}
  M -->|yes| N[no decision → Read runs]
  M -->|no| A[ask, reason in the chat language]
  A -->|human approves| RUN[Read runs]
  A -->|declined / headless| X[not read]
  RUN --> P[PostToolUse dev-access-approve.sh: record the hash if remember=always]
```
