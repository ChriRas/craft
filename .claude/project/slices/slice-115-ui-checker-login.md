# Slice 115 — ui-checker-login

> Completed: 2026-12-20
> Commits: 48b2003..eade358 (direct on main) · epic-009 (autopilot-browser-pruefung), entry `ui-checker-login` · D44 (Login, amended)

## What

The visual check (the measurement and the `ui-checker`) now runs behind a login. The human saves their session once
with `scripts/visual-login.sh save` under a key; every check restores it and proves with a required marker (a text or a
URL) that it is still logged in. An expired session ends the check as `cannot-run` with the exact command to save it
again — never a pass. The secrets guard keeps every agent from loading or driving that session around CRAFT's helpers.

## Why

- The marker is required because an expired session that shows its login page at the same URL would otherwise be
  measured in silence (slice-113's R1-5).
- The session is saved once, at the close and only after the marker, because agent-browser's `--restore-save always`
  autosaves a logged-out state over the human's session at launch; a marker the logged-out page shows too is refused
  before anything opens.
- Every call runs under a deny-default action policy of agent-browser's action names — the documented categories block
  nothing in 0.41.0.
- The guard denies loading a session directly and any direct call into a `craft-` session, since a restorable session
  would turn slice-114's R1-4 into a leak of the human's login — narrow on purpose, so the human's own agent-browser
  sessions stay free.
- A seed account's automated form login is its own epic entry, `seed-login`.

## Walk-through

The slice plan carries `- login :: restore <key> check-text "…"` (or `check-url <glob>`). In `/craft:test` 5a
`visual-measure.sh` starts agent-browser with `--restore <key>`, the marker, `--restore-save never` and its policy, then
reads `restoreStatus`: only `loaded` is measured; any other value is `cannot-run session_*:<key>` with `SAVE_CMD=`. The
`ui-checker` reaches the browser only through `visual-browser.sh`, which reads the login from the one slice plan (through
`visual-measure.sh --login`) and checks it the same way — an expired session exits 5 with the save command. Saving,
`visual-login.sh` first proves the marker absent in a session with no saved state, opens a headed window, waits for the
marker, saves once at the close and verifies with a headless restore (`saved-unverified` when that fails — the earlier
session was replaced). Phase 5 found B1: a headed start is an explicit `launch` action the policy judges; `launch` is
allowed in every policy, and `save` names agent-browser's `✗` line as `ERROR=`.

## Decisions

- **Restore only; the seed account's form login is its own epic entry `seed-login`** (user) — for a seed account the
  human saves the session once like any other. *Why not* a form login here: a grammar for login URL, fields and
  credentials plus a form-filling helper is as large as the rest of the slice. Trade-off: a saved session can expire and
  stop an autopilot run. Recorded as D44's amendment.
- **The login line requires a logged-in marker: `check-text` or `check-url`; no `check-fn`** (user) — closes
  slice-113's R1-5. *Why not* `check-fn`: arbitrary JavaScript, `eval` by another name.
- **The guard rule ships in this slice, narrow to CRAFT** (user) — loading a session directly is always denied; the
  human's own sessions without a restore stay free. *Why not* a broad rule: it would break the human's agent-browser
  workflows in other projects; *why not* restore flags only: it would miss reading a `craft-` daemon session CRAFT had
  already restored.
- **Every CRAFT browser call runs under a `craft-` session name**, the login save included — the guard rule's
  precondition.
- **Every direct call into a `craft-` session is denied, not only cookies / storage / state / eval** — agent-browser has
  many commands that can show session data, and a list of them would rot. Known limit by conduct: `--cdp` /
  `--auto-connect` / `connect`, and an agent-browser named at run time.
- **Review round 1 widened the guard** — the call is found as any word of a segment (timeout, xargs, a loop's `do`,
  every package launcher); a session the guard cannot know is denied whatever the command; a config holding
  restore / sessionName / state / profile is a load; the hook's own environment counts. Accepted cost: a mere mention
  such as `echo agent-browser --session craft-x` is denied too.
- **`save` proves the marker against a logged-out session first** (review R1-4) — 3 s in a session with no saved state;
  shown → `REFUSED=marker_shown_logged_out`, nothing written.
- **agent-browser 0.41.0, probed for real** (the upstream docs describe a newer version):
  - the key finds the state, not the session; the file is `<key>-<session>.json`;
  - a failed marker check is exit 0 with the page opened — `restoreStatus` (`loaded` / `loaded_but_invalid` /
    `missing`) is the only signal, and only `loaded` goes on;
  - `--restore-save never` stops the periodic autosave too; `always` saves at launch; a close overrides the save policy
    only when it names the key;
  - the action policy matches action names (`navigate`, `wait`, `evaluate`, `cookies_get` …), not categories; a
    launch option (`--headed`, `--allow-file-access`) makes the launch an explicit `launch` action it judges (B1);
  - a launch setting such as `AGENT_BROWSER_DEFAULT_TIMEOUT` that changes between calls relaunches the browser on a
    blank page;
  - state lies under `~/.agent-browser/sessions/` (a namespace: `namespaces/<ns>/state/sessions/`); the session socket
    path may not pass 103 bytes, so a key is at most 32 characters.

## Commits

- `48b2003` — feat(hooks): deny direct agent-browser calls that load or drive a saved session
- `3b06bb8` — chore(plans): bump slice counter to 116
- `2185b3d` — feat(scripts): log the visual check in through a saved session
- `eade358` — docs: record the visual check's login

## Follow-ups

- (review round 1, pre-existing — slice-106 R3-8) the guard's stages 1–2 still read only the first word after the
  wrappers: `timeout 5 env`, `for i in 1; do printenv; done`, `for i in 1; do grep -r canary .; done` pass. Stage 4's
  any-word scan is the model for a fix.
- (seen during the build) `~/.agent-browser/` holds about 150 `craft-visual-slice-90x-<pid>.target` files the harnesses
  leave behind — agent-browser's per-session target files are not cleaned up.
- (known limit) `--cdp` / `--auto-connect` / `connect` drive the human's running Chrome with all its logins; covered by
  conduct only.

## Verification

Phase 5, interactive: the human ran `visual-login.sh save` headed against a local cookie-login demo — it first read
`browser_error` (B1: the deny-default login policy refused the explicit `launch` a headed start sends; fixed, `launch` in
all three policies, `ERROR=` names agent-browser's reason), then `RESULT=saved`. The measure with the saved login passed
(4 measurements); after a server-side expiry it read `cannot-run session_expired:demo115` with `SAVE_CMD=`, and `check`
read `expired` (`loaded_but_invalid`). The human answered [W]. Phase 8: round 1 — R1-1 Heavy + Local (stage 4 saw
agent-browser only as the first word) and R1-2 – R1-5 Light + Local fixed in-phase, each with harness cases (stub and
real browser). At commit all 36 harnesses green (secrets-guard 703, visual-measure 161, visual-findings 121).

## How (Diagram)

```mermaid
flowchart LR
  H([Human]) -->|once, headed| S[visual-login.sh save]
  S -->|marker seen → close --restore-save always| ST[(~/.agent-browser/sessions/key-…)]
  P[Slice plan: - login :: restore key check-text] --> M[visual-measure.sh]
  P --> W[visual-browser.sh]
  C[ui-checker] --> W
  ST -->|--restore key, --restore-save never, policy| M
  ST -->|same restore| W
  M --> R{restoreStatus}
  W --> R
  R -->|loaded| OK[measure / judge → ## Visual Evidence]
  R -->|other| CR[cannot-run session_*:key + SAVE_CMD=]
  G[secrets-guard] -.denies direct load / craft- session.-> ST
```
