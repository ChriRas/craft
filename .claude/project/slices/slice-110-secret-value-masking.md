# Slice 110 — secret-value-masking

> Completed: 2026-12-15
> Commits: e41cf06..3b2e665 (direct on main) · roadmap F13 (F11 part c) · builds on slice-106 (F11), slice-107 (F14)

## What

A secret value a tool prints despite the guard — a script that loads `.env` itself, a test log, a stack trace — reaches
the model as `‹masked:KEY›` instead of the value, for every tool and in subagents too (F13). Until now the guard stopped
only reads it recognises by name; what a program opened and printed itself landed in the context.

## Why

The guard judges names, never content, so a second point behind the tool call is needed: Claude Code's PostToolUse
`updatedToolOutput`, which a probe showed reaching the model for Bash, Read, Grep and MCP when the shape matches. The mask
runs inside the guard (`--mask`), so what a secret file is stays defined once. A value is secret by a whole part of its
key's name (PASSWORD, SECRET, TOKEN, KEY, AUTH, CREDENTIALS, PRIVATE, DSN — not when the last part names a setting: _TTL,
_HOST, _PATH, _FILE, _NAME, _DRIVER …) or by really looking random (20+ characters mixing upper, lower and digits without
`. : @ -`, or hex of 32+); always: PEM in any quoting, JWTs, a URL's userinfo (a token user, a Sentry DSN, an `@` in the
password) and a bare value (base64 with padding too); never: `${VAR}`, numbers, hosts, paths and what a tracked
`.env.example` publishes — two review rounds showed the looser rules masking hosts, versions and file paths, so Edits
stopped matching. What the human's uid cannot read, the agent's tools cannot print: a missing or unreadable file holds no
value and withholds nothing. git runs with the guard's probe flags (no fsmonitor) and reaches submodules and nested
repositories. Values are read per call and never stored. Known limits: JSON / .netrc / .npmrc, values encoded another
way, a non-random value under a harmless name, sudo / containers, PostToolUseFailure, a hook that crashes before Python
or overruns its 15 s timeout; telemetry keeps the original.

## Walk-through

A tool runs; Claude Code calls `hooks/secrets-mask.sh`, the wrapper starts `secrets-guard.sh --mask`. A response without a
string of 8 characters ends there. Otherwise git lists each root's files (node_modules left out, probe flags on) and
recurses into submodules and nested repositories (os.walk outside git); a prefilter on names and the project's path
patterns narrows them and the guard's `classify` decides per file. The values are chosen by name or randomness, minus
what tracked example files publish, and replaced, longer first, by `‹masked:KEY›` — every string in place, so the shape
stays. In doubt (the time bound, an internal error) the output is withheld, image blocks kept. Evidence: the harness
98/0, the suite 34/34, a headless probe, the human's demo.

## Decisions

- **Values are read per call, in memory only (user)** — nothing is stored, no hash file. *Why not* a salted hash store:
  a hash cannot be searched for in output text, and a stored copy is one more place a secret lives.
- **The mask names the key (user)** — `‹masked:KEY›` (or the file's name for a PEM line or a bare value), so the agent
  still understands what stood there and does not try to get it another way; the bound rule sentence says so.
- **Every tool, fail-closed (user)** — one PostToolUse entry with matcher `.*`; in doubt (the time bound, an internal
  error) every string but the shape keys and image blocks becomes a notice. Without python3 nothing is printed: the
  PreToolUse guard already denies every guarded call then.
- **The dev file stays free (user)** — only while the guard's own `dev_file` / `dev_checks` pass (review R1-2); a
  failed check means its values are masked.
- **Classification: name OR randomness (user, rounds 1–3)** — a whole part of the key's name (camelCase split, trailing
  digits dropped, the endings PASSWORD / PASSWD / SECRET / TOKEN / APIKEY; not with a setting as last part: _TTL, _HOST,
  _PATH, _FILE, _NAME, _DRIVER, _PREFIX …) or a really random value; always PEM, JWT, URL userinfo, bare values; never
  `${VAR}`, numbers, hosts, paths, tracked example values. *Why not* "every value of 8 characters": round 1 showed it
  masking `127.0.0.1` and file paths, so Edits stopped matching.
- **Unreadable or missing means no value (user, R2-8)** — what the human's uid cannot read, the agent's tools cannot
  print; withholding every output because of a docker volume made CRAFT unusable there. sudo / containers are the limit.
- **git lists the files (user, R1-4)** — with the guard's probe flags (no fsmonitor, slice-106's rule), node_modules
  excluded, submodules and nested repositories recursed; os.walk outside git. 200k files ~0.5 s per call.
- **The mask runs inside the guard (agent)** — `secrets-guard.sh --mask`, so `classify` stays the one definition of a
  secret file. `CRAFT_MASK_FORCE_DOUBT` is a test seam that can only withhold.
- **Probes (agent, Claude Code 2.1.347)** — the response shapes of Bash, Read, Grep and MCP were captured headless; a
  same-shape `updatedToolOutput` reached the model for all four; an end-to-end probe with `--plugin-dir` masked a
  printed password and left ordinary values unchanged.
- **`onFailure` stays unset (agent)** — what `block` would do after a tool ran is not verified; a hook that crashes
  before Python or overruns its 15 s timeout lets the output pass unmasked (a known limit).

## Review

Three Phase-8 rounds (the cap). Round 1: 4 Heavy, 5 Light — the length-only rule masked harmless values, the dev
exclusion was too broad, PEM inside .env and escaped quotes were missed, a 100k-file tree took 1.5 s per call and 200k
withheld everything; all looped back to Phase 4. Round 2: 8 Heavy, 7 Light — the randomness test and the substring name
rule still masked hosts and versions, URL userinfo tokens, PEM in single quotes, submodules, a deleted tracked file,
git without the probe flags (a repository's fsmonitor ran), an unclosed quote and an unreadable directory; all looped
back. Round 3 (final): 2 Heavy, 8 Light — host-shaped or single-quoted `$` passwords and glued names (PGPASSWORD) leaked,
a starter `KEY=` file masked its own text, a FIFO blocked; fixed in-phase (5, the fix cap), shown by harness cases no
later round reviewed. Five edges went to follow-ups (roadmap F13b).

## Commits

- `e41cf06` — chore(plans): bump slice counter to 111
- `90d78b1` — feat(hooks): mask secret values that slip through (F13)
- `3b2e665` — docs(roadmap): ship F13

## Follow-ups

Collected as roadmap **F13b** (mask hardening):

- R3-4 (Light · Local) — an unclosed quote closes at a later quoted line and swallows the entries between (a malformed .env).
- R3-5 (Light · Local) — a symlink with a harmless name to a secret file outside the roots passes the prefilter unmasked.
- R3-6 (Light · Local) — a secret in a URL's path or query (a webhook URL) is never masked, even under a secret name.
- R3-7 (Light · Local) — a 32+-hex value such as a commit SHA kept in a secret file is masked wherever it appears (the
  `*_KEY_PREFIX` part was fixed in-phase).
- R3-8 (Light · Local) — withholding a response shape no probe captured (a notebook, a PDF) may fail Claude Code's shape
  check and fall back to the original.

## How (Diagram)

```mermaid
sequenceDiagram
    participant T as Tool (Bash, Read, Grep, MCP …)
    participant C as Claude Code
    participant W as secrets-mask.sh
    participant G as secrets-guard.sh --mask
    participant F as secret files (project, worktrees)
    participant M as Model
    T->>C: tool_response
    C->>W: PostToolUse event
    W->>G: exec --mask
    G->>F: classify + read values (dev file left out)
    G-->>C: updatedToolOutput (‹masked:KEY›, same shape) — or nothing
    C->>M: masked output
```
