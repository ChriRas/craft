# Dev Access — credentials for a declared test system (F14)

> Status: concept (2026-12-13, user). Builds on slice-106 (F11, `hooks/secrets-guard.sh`). To be planned as its own slice.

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
   `Production-Hosts:` line as a tripwire.
3. **The human approves each read.** For exactly that file, the hook answers `permissionDecision: "ask"` and not
   `"deny"`. Claude Code then shows the human a permission prompt with the reason. The agent cannot forge that click,
   even if it edited rules.md.

**Automatic checks before the prompt** (any failure → deny, as today):
- The header line is present, and `environment` is one of local / development / staging / test.
- The file is gitignored and not tracked, so it can never be committed.
- Every URL and host in the file belongs to the declared hosts, and none is on `Production-Hosts:`. One live host
  pasted in by mistake denies the whole file.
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

**Not documented, so a probe settles these before the build:** a hook `"ask"` against a matching `permissions.allow`
rule; the `"ask"` prompt raised from a subagent; behavior in acceptEdits / bypassPermissions.

## Known limits

- **Whether a host really is a test system, only the human knows.** The host list is the human's statement. A staging
  system that holds real customer data counts as live.
- **A value that has been read stays in the transcript.** Dev credentials should be dedicated, rotatable test accounts,
  never a personal login.
- **The prompt appears on every read** (in practice about once per session). Remembering the approval for a session
  would be possible: PostToolUse fires only after a run that ran, so after an approval. That is left for later.
- **An autopilot run (headless) gets no dev access**, because `"ask"` turns into a denial. A pre-approval in the run's
  briefing would be its own later step.

## Options left for the planning dialog

- The file's location and format (`.craft/dev-access.env` vs a structured file with one entry per environment).
- Whether Bash (`cat` of the dev file) also leads to the prompt, or only the Read tool.
- Injecting placeholders instead of reading values (the agent writes `$CRAFT_DEV_ADMIN_PASS` and a wrapper fills it
  in). This works for curl, not for a browser login through a tool. Possibly later.
- The interplay with F13 (masking): the masker must not mask an approved dev value, or must mask it deliberately.
