# Slice 121 — seed-login

> Completed: 2026-12-27
> Commits: f3dc5d7..c654a93 (direct on main) · epic-009 (autopilot-browser-pruefung), entry `seed-login` · D44 (Login, amended)

## What

The browser check now logs in by itself. When the slice plan carries a `- login :: form …` line with the seed's test
account, the measure, the `ui-checker` and the demo fill in the page's own login form. Nobody saves a session first,
nothing expires, and an autopilot run no longer stops for it. The saved session (`login :: restore`) stays as it was, for
real accounts.

## Why

A saved session can expire and then stops an autopilot run — needless for a public test account. Only what is shown to
be public and local is typed: the seed file is tracked by git and no secret file, user and password stand in it word for
word, and the login host is local, after a redirect too; doubt types nothing. A failed login is `cannot-run`, never a
pass. The price: seed passwords held only as a hash are refused, and a login the slice itself broke stops the run
instead of going back to the builder.

## Walk-through

One helper, `scripts/visual-form-login.sh`, logs in for all three entries. It reads the plan line through
`visual-measure.sh --login`, checks the credentials' origin and the user's deny / ask rules, opens the login page and
refuses when that page already shows the logged-in marker. It fills both fields, submits and waits for the marker, and with a
marker text opens the first page and wants it there too; only then is anything measured. The checker and the demo log in whenever their browser session is not running yet, and every
measure first closes checker and demo sessions left open. A login that fails closes the browser session and gives only
the reason, never the password.

## Decisions

> Captured as architectural / product decisions surface. Phase 9 walks each entry with `[K]/[I]/[R]/[D]` promotion dialog.

- **All three browser entries log in from the same plan line** (user, 2026-12-27) — measure, `ui-checker` and demo. *Why
  not* measure and checker only: the demo at the epic's end would still need a saved session.
- **A failed seed login is `cannot-run`, not a Heavy finding** (user) — it stops with its reason and never passes. *Why
  not* a finding for the builder: rejected with the effect question. Trade-off: a login the slice itself broke stops an
  autopilot run instead of looping back.
- **The credentials' origin is checked mechanically, doubt refuses** (user) — D44 allows typing only a public, local seed
  account. The line names the seed file; it must be git-tracked and no secret file, hold user and password word for word,
  and the login host must be local (`localhost`, `127.0.0.1`, `::1`, `*.localhost`, `*.test`). *Why not* the host alone:
  that the values are public would be trusted only. *Why not* another tracked file naming the password: not chosen.
  Known limits: a password the seed holds only as a hash is refused, and so is a new seed file git does not track yet.
- **Existing harnesses are extended, no new one** (user) — no count to raise in several files.
- **The credentials stand in the plan line** (accepted with the sub-tasks) — they are public in the repo already. Output
  and evidence still never repeat the password.
- **Submit is Enter in the password field, `submit "<selector>"` optional** (accepted with the sub-tasks).
- **A marker the login page already shows is refused** — the form login's counterpart of slice-115's R1-4: such a marker
  proves nothing.
- **Probed on agent-browser 0.41.0** (build, 2026-12-27): (a) a changed `--action-policy` restarts the browser on a
  blank page and the login is gone → one policy per session, a new `measure-form` (the measure's actions plus wait,
  waitforurl, url, fill, press, click); a plain measure still may not type. (b) `agent-browser session list` names the running
  sessions → `visual-browser.sh` logs in when its session does not run; nothing is stored.
- **A measure closes a checker or demo session left open** — found in the first real run: it would count as logged in
  although the server behind it had restarted. A browser that restarts during a measure reads `login_lost`.
- **A failed form login reuses exit 5 with `SESSION=login-<state>:<reason>` and no `SAVE_CMD=`** — the checker and the demo
  already treat exit 5 as "cannot run"; there is no session to save.
- **`--login` never prints the password**; only `--with-password`, the helper's own call, does.
- **Known limit:** Enter submits a form with several fields only when it has a submit button (browser behaviour); a form
  without one needs `submit "<selector>"`.
- **The marker must hold for the pages, not only for the login** (review R1-1) — pages on the login's host, and a
  `check-text` marker shown on the first page too, the meaning it has for `restore`. With `check-url` a login lost on the
  same host at the same URL stays unseen — a known limit.
- **"Logged in" is the running session plus a finished mark** (review R1-2, revises "nothing is stored" above) — the mark
  alone never counts; it only tells a finished login from a cut-off one.
- **README unchanged** — it does not describe the visual check's login.

## Commits

- `f3dc5d7` — chore(plans): bump slice counter to 122
- `20d4b89` — feat(scripts): log the visual check in with the seed account
- `c654a93` — docs: record the seed account's form login

## Follow-ups

- (R1-3, Light · Rethink) the seed is read in the working tree, so a value that is only a local uncommitted edit of the
  tracked file counts as public; comparing with HEAD would refuse an account the slice itself adds

## Verification

Phase 5: a demo script against a local login server with the real agent-browser — pass with nothing saved, pass again
after the server had dropped every session, `cannot-run` for a wrong password, a password the seed does not hold and a
host that is not local. The human answered [W]. Not shown: the changed command and agent prose in a live session, and the
login in the demo's visible window (stub only). Phase 8, round 1: R1-1 Heavy + Local, R1-2 and R1-4 Light + Local fixed
in-phase with harness cases (R1-1 also for real and by mutation), R1-3 → follow-up. Harnesses: all 40 green at the end of
Phase 4; after the review fixes the affected ones again (visual-measure 229, visual-findings 193, demo 82, epic gate 53).

## How (Diagram)

```mermaid
flowchart LR
  P[Plan line: login :: form] --> M[visual-measure.sh]
  P --> B[visual-browser.sh<br/>ui-checker, demo]
  M -->|closes old sessions| L[visual-form-login.sh]
  B -->|session not running| L
  L --> O{Seed tracked, values in it,<br/>host local, rules allow?}
  O -->|no| R[cannot-run: login_refused]
  O -->|yes| F[Fill, submit, wait for marker]
  F -->|marker missing| X[cannot-run: login_failed]
  F -->|marker seen| G[Measure, check, demo]
```
