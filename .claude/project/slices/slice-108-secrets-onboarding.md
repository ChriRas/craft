# Slice 108 — secrets-onboarding

> Completed: 2026-12-14
> Commits: 1d6b151..3d0c08a (direct on main) · roadmap F15 · builds on slice-106 (F11) and slice-107 (F14)

## What

CRAFT now asks each project once about two things: secret files beyond the guard's defaults, and a dev / staging system
whose credentials the agent may use — never a live system's. `/craft:onboard` asks, and `/craft:prime` asks whenever
rules.md lacks `## Secret Files` or `## Dev Access`, so projects onboarded before F11 / F14 are reached after an update.
`scripts/secrets-setup.sh` writes the answers: the sections in rules.md, and the dev file with its header line only
(mode 600, gitignored); an existing dev file is never opened — its header is printed for the human to paste.

## Why

The missing section is the signal, not a version, so it works after any update from any version. A "no" writes the
template's placeholder (never asked again), "later" writes nothing (prime asks again); onboarding has no "later". The
agent writes a declaration only word for word from the human's answers — the bound rule sentence says so now. An
existing dev file stays unread, because reading even its first line in a script is the detour the secrets rule forbids.
The helper keeps no copies (section texts from the template, environments from the guard), and the dialog is defined
once, in prime's step 4i, which onboard borrows. The demo found B1: the guard denied the helper call naming an existing
dev file; the guard now leaves exactly that one value of a plain helper call unjudged and judges the rest as before.

## Walk-through

prime-report.sh runs `secrets-setup.sh --check`; a missing section prints a `·` line and `ACTION=offer-secrets-setup`
with `MISSING=`. The agent reads prime.md 4i and asks two questions in one dialog, then the follow-ups one by one
(environment, hosts, production hosts, file, how long an approval lasts). One plain `--apply` call checks every answer
first (a refusal writes nothing), writes rules.md atomically, adds a `.gitignore` rule if needed, creates the file or
reports `exists` with `HEADER=`, and finally sends a real Read event to the guard — `ask` is expected, the agent shows
✓ or ⚠. Onboard runs the same step and also replaces the template's placeholder sections.

## Decisions

- **Routes: onboard + prime (user)** — prime detects the missing section, not a version. *Why not* a version compare:
  it would miss a project whose rules.md was edited by hand and ask again after every update.
- **The rule sentence gets one exception (user)** — the bound `craft:secrets-rule` sentence (baseline + four agents) now
  says `/craft:onboard` and `/craft:prime` write a declaration only word for word from the human's answers; the
  template is worded to match. Promoted to intent.md together with the B1 fix.
- **An existing dev file is never opened (user)** — the helper checks existence, gitignored and untracked, and prints the
  header line to paste. *Why not* read its first line: that is the detour the secrets rule forbids.
- **Three answers in prime (agent)** — set up / no (the template's placeholder, never asked again) / later (nothing
  written, asked again). Onboarding offers no later.
- **One dev file per dialog (agent)** — more are added by hand in the template's format.
- **Added patterns only (agent)** — exceptions (`!<pattern>`) stay the human's hand edit: an exception frees a file from
  the guard.
- **One rule, one place, direction as for 4f / 4h (agent)** — the dialog is defined in prime step 4i; onboard's Secrets
  Setup sub-procedure borrows it and names only its differences. *Why not* the plan's reverse direction: every other
  shared step points from onboard to prime.
- **A `placeholder` state (agent)** — a section byte-equal to the template's counts as a placeholder and is replaced where
  it stands; onboard asks for `absent` and `placeholder`, prime only for `absent`. Known limit: a "no" written by an
  older template reads as `present` — harmless, it was answered.
- **Gitignore coverage by an in-repo rule only (agent)** — ensure-gitignore.sh's rule; a global excludes file does not
  travel with the repository.
- **B1 fix: one narrow guard exception (user, promoted to intent.md)** — stage 1 does not judge the `--dev-file` /
  `--secret-files` values of a plain `bash <secrets-setup.sh> …` call: the script by its real path next to the guard,
  each option at most once, no operator / redirection / substitution / glob outside quotes, no `$` `` ` `` `\` inside
  double quotes; the rest of the command is judged as before. *Why not* the human running a printed `!` command: the
  most common case (an existing `.env.staging`) would always need it. The build's probe had covered a new file only.
- **A default pattern is named, still written (agent)** — `PATTERN=<p> DEFAULT=yes`; the human's answer, word for word.

## Review

One Phase-8 round: 0 Heavy, 7 Light, all fixed in-phase (fix cap 5 exceeded by 2 small harness-only fixes) — the
`--secret-files` value and a quoted project path with `( ) & #` still tripped B1 (R1-1, R1-2), 4i's false `⚠` for an
existing file before its header is pasted (R1-3), a failed rules.md write left .gitignore / dev file / temp file behind
and a non-UTF-8 or CRLF .gitignore was not kept (R1-6), 4i did not say where the guard's `--defaults` lives (R1-7), and
two harness gaps (R1-4, R1-5). The reviewer found no route for a secret's bytes through the exception (shlex vs bash and
zsh, the realpath check, fail-closed). The fixes are shown by harness cases; no later round reviewed them.

## Commits

- `1d6b151` — docs(pages): document secrets onboarding
- `dfa5691` — docs(roadmap): ship F15
- `a01cf4a` — chore(plans): bump slice counter to 109
- `3d0c08a` — feat(onboard): ask for secret files and dev access in onboard and prime (F15)

## How (Diagram)

```mermaid
sequenceDiagram
    participant P as /craft:prime (or onboard)
    participant R as prime-report.sh
    participant H as secrets-setup.sh
    participant G as secrets-guard.sh
    participant F as rules.md / .gitignore / dev file
    P->>R: run checks
    R->>H: --check
    H-->>R: STATUS=absent → ACTION offer-secrets-setup
    P->>P: dialog (4i): patterns, environment, hosts, prod hosts, file, remember
    P->>G: Bash: plain --apply call (PreToolUse)
    G-->>P: allow (--dev-file value unjudged)
    P->>H: --apply
    H->>G: --defaults (DEV_ENV, SECRET)
    H->>F: sections, gitignore rule, file with header (or exists)
    H->>G: Read event for the dev file
    G-->>H: ask
    H-->>P: RESULT / HEADER / GUARD lines
```
