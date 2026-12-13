# Dev Access — credentials for a declared test system (F14)

> Status: built in slice-107 (2026-12-13); concept by the user the same day. Builds on slice-106 (F11, `hooks/secrets-guard.sh`). Planned as slice-107 (2026-12-13): Read tool only, format A (one `.env`-style file per environment), placeholders later.

## The need

The secrets guard keeps every secret out of the context. Development sometimes needs the opposite: the agent looks
at a frontend, logs into it, or calls an API — on a **local, development or staging system the human has declared as
such**. For those systems only, the agent may read and use user names, passwords and API keys. Never for a live system.

## The core of the design

The guard cannot tell from a value whether it belongs to a test system or to production, so the guard's patterns are
**not** loosened. Instead, one narrow exception opens, and it rests on three keys:

1. **A file of its own** for dev credentials, e.g. `.craft/dev-access.env` — never the general `.env`. Its first line
   declares the environment:
   `# craft:dev-access environment=staging hosts=staging.example.test,localhost:8000`
2. **A declaration in rules.md** under `## Dev Access (optional)`: the file's path, the allowed hosts, and a
   `Production-Hosts:` line as a tripwire — required since review round 3 (`none` when no live system exists): a
   tripwire that is missing or written in a form the hook cannot read turns dev access off instead of disappearing.
3. **The human approves each read.** For exactly that file, the hook answers `permissionDecision: "ask"` and not
   `"deny"`. Claude Code then shows the human a permission prompt with the reason. The agent cannot forge that click,
   even if it edited rules.md.

**Automatic checks before the prompt** (any failure → deny, as today):
- The header line is present, and `environment` is one of local / development / staging / test.
- The file is gitignored and not tracked, so it can never be committed.
- Every URL and host in the file belongs to the declared hosts, and none is on `Production-Hosts:`. One live host
  pasted in by mistake denies the whole file. Built (review R1-2): every host of every URL authority (scheme-relative and multi-host
  included) and the value of a key ending in HOST, HOSTS, HOSTNAME, DOMAIN, SERVER, SERVERS, ENDPOINT or ADDR.
  **Known limit:** a bare host under any other key (`DB=db.prod.example.com`) is not seen; the prompt, which names
  the header's hosts, is the last check.
- Only a targeted Read of exactly this file reaches the prompt. Recursive searches, environment dumps and every other
  secret stay denied.

**Rule sentence (bound copies, `craft:secrets-rule`), extended:** a dev value may be used against its dev host (a
browser login, a curl). It never goes into code, tests, logs, commits, plans or handoffs.

## Verified facts (code.claude.com, 2026-12-13)

- PreToolUse `"ask"` prompts the user, and `permissionDecisionReason` is shown in the prompt (hooks.md).
- Auto mode still shows the prompts that hooks force; its classifier does not resolve them (permissions.md, auto mode).
- `claude -p` with no one to answer: the call is denied, and Claude reads the reason (headless.md, hooks.md).
- `dontAsk` mode: anything that would prompt is denied (implied for a hook `"ask"`).
- The precedence of hook decisions is deny > defer > ask > allow. Deny and ask rules apply regardless of the hook.
- PostToolUse fires only after a tool completes successfully, and its payload carries `session_id`. No hook event
  reports whether the human approved or declined a prompt. PermissionDenied does not fire on a declined dialog.

**Not documented, so a probe settled these before the build** (slice-107 sub-task 1, 2026-12-13, Claude Code 2.1.346,
`claude -p` from a scratch project; a stub plugin whose PreToolUse hook answers `"ask"` for one file; a canary in it):

| Case | Result |
|---|---|
| no allow rule | not read, the reason reached the agent, canary 0 |
| `--allowedTools "Read"` | not read — an allow rule does **not** turn the hook's `ask` into an allow |
| `--allowedTools "Read(./data.txt)"` (exact path) | not read |
| `--permission-mode bypassPermissions` | not read — the hook's `ask` holds even there |
| `--permission-mode acceptEdits` + allow Read | not read |
| `--permission-mode auto` | not read; listed under `permission_denials` |
| a subagent (Agent tool) reads the file | the hook fires inside the subagent too; not read, the reason reached it |

So no permission rule or mode lets a hook `ask` pass without a human, which is the property F14 rests on. What headless
cannot show is the interactive side: that the prompt appears in a normal session, in auto mode and for a subagent's
call. Phase 5 (the human) covers the main session; a subagent's prompt in an interactive session stays unshown until then.

## Known limits

- **Whether a host really is a test system, only the human knows.** The host list is the human's statement. A staging
  system that holds real customer data counts as live.
- **A value that has been read stays in the transcript.** Dev credentials should be dedicated, rotatable test accounts,
  never a personal login.
- **The prompt appears on every read** — unless the human puts `remember=always` in the file's header (slice-107,
  Phase 5 [U]): then the PostToolUse hook `hooks/dev-access-approve.sh`, which fires only after a Read that ran (so after
  the click), records the content's sha256 in `.craft/dev-access-approved`, and a later Read of the same content passes
  without a prompt until the file changes. The agent cannot forge a record without the hash, i.e. without reading the file.
- **An autopilot run (headless) gets no dev access**, because `"ask"` turns into a denial — except for a remembered file:
  the human's one click covers headless runs too, by design.

## Options left for the planning dialog

- The file's location and format (`.craft/dev-access.env` vs a structured file with one entry per environment).
- Whether Bash (`cat` of the dev file) also leads to the prompt, or only the Read tool.
- Injecting placeholders instead of reading values (the agent writes `$CRAFT_DEV_ADMIN_PASS` and a wrapper fills it
  in). This works for curl, not for a browser login through a tool. Possibly later.
- The interplay with F13 (masking): the masker must not mask an approved dev value, or must mask it deliberately.
