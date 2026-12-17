# Slice 111 — agent-browser baseline

> Completed: 2026-12-17
> Commits: 907212e..5f27204 (direct on main) · epic-009 (autopilot-browser-pruefung), entry 1 · design record `.claude/project/design/visual-check.md`

## What

`/craft:prime` now names the real agent-browser source (https://github.com/vercel-labs/agent-browser) and the install
commands for the OS when the tool is missing, and warns with an update command when it is older than 0.38.0 — the first
release with every feature the epic's browser check uses. README and the docs site say the same. Until now the
missing-tool message pointed to a repository that does not exist (`github.com/snadi/agent-browser`, 404), and nothing
checked agent-browser's version.

## Why

- The epic (epic-009, roadmap F10) rests its slice and epic browser checks on agent-browser; prime has to see a missing
  or too-old one before a run depends on it.
- The minimum, the source and the commands are defined once, in `scripts/check-toolchain.sh` beside `BASH_MIN`;
  `prime-report.sh` and `references/prime.md` carry no copy, and README / docs carry bound copies that
  `scripts/test-toolchain-check.sh` checks against real helper runs (rules.md → Tabus: no unbound copy).

## Walk-through

At session start `prime-report.sh` runs the toolchain helper first. It reads the first line of
`agent-browser --version`, compares the version numerically with 0.38.0 and reports ok / too-old / unknown / missing,
with the source and the OS's install and update commands. prime-report then prints a `✗` line and the one abort when
agent-browser is missing, a `⚠` line below the Tools line (prime goes on) when it is too old or its version unreadable,
and `agent-browser ✓ (<version>)` otherwise. Without the helper's output the `✗` line points to the README instead of
inventing a command.

## Decisions

- **Too old warns, never aborts** (user) — only the epic's later browser check needs the features; what a run does when
  that check cannot run is the check slices' rule (the epic: stop, never a silent skip). *Why not* abort like a too-old
  bash: it would block projects without a UI over a tool they do not use yet.
- **Minimum 0.38.0** — `--input-mode` (smooth / human) first appears in 0.38.0 (upstream CHANGELOG); `--session`
  (0.34.0), `a11y` (0.33.0), `diff screenshot` (0.13.0), `record`, `screenshot`, `eval`, `get box`, `--state`,
  `--headed` are older. A later slice that needs a newer feature raises the one constant. *Why not* the latest release
  (0.45.1): no feature the checks use needs it.
- **The constant lives in `scripts/check-toolchain.sh`, beside `BASH_MIN`** — that helper already owns minimum versions and
  OS-aware install commands, and prime-report reads its keys. Its `AGENT_BROWSER=` verdict never changes `STATUS=` or
  the exit code; whether agent-browser is missing stays prime-report's verdict. *Why not* a check inside prime-report: a
  second copy of the URL and the commands.
- **Install commands verified upstream** (https://agent-browser.dev/installation, the vercel-labs README, 2026-12-17) —
  `brew install agent-browser` / `npm install -g agent-browser`, then `agent-browser install`, on Linux
  `agent-browser install --with-deps`. The `--version` format is undocumented upstream (local 0.41.0 prints
  `agent-browser 0.41.0`); an unreadable output is `unknown` (⚠), never `too-old`.
- **`agent-browser upgrade` exists only from 0.21.1** (review R1-1, CHANGELOG verified) — below it, or with the version
  unreadable, the helper names the OS's package command (`brew upgrade agent-browser` / `npm install -g
  agent-browser@latest`). *Why not* always the package command: `upgrade` also covers Cargo installs.
- **`prime-report.sh` runs the toolchain helper before it builds the missing-tools list** — the agent-browser line takes
  its command and source from it; the tools line takes the version from it too (fallback: the binary).
- **Step 1b is a plain heading below the `tool-health` anchor** — that section sits at its 3,900-byte budget and no
  `ACTION=` reads the version rules; the table row and one bullet in `tool-health` carry what `/craft:onboard` (which
  reads only that section) needs, including the no-helper-output text (review R1-2).
- **0.44.0 behavior changes** (unknown flags rejected, refs from a replaced document fail, `fill` / `type` check the
  target first) are no reason to raise the minimum — recorded for the check slices, which must use the stricter behavior.
- **Out-of-scope fix, approved by the user** — `test-toolchain-check.sh`'s handoff-notifier fixture ignores the user's
  git config (`GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1`, the pattern of 12 other harnesses): a global
  `commit.gpgsign` through a locked 1Password SSH agent failed the fixture commit and turned the case red with empty
  output. Kept here, not promoted to rules.md (user).
- **Verify timeouts** — `test-reference-sections.sh` takes ~690 s and `test-prime-report.sh` ~145 s here, above
  `verify-run.sh`'s 600 s default; the plan's checks carried `timeout=1200` / `timeout=900`.

## Commits

- `907212e` — feat(prime): name agent-browser's real source and check its minimum version
- `93c0e9c` — docs(design): add the visual-check design record (epic-009)
- `5f27204` — chore(plans): bump slice counter to 112 and epic counter to 10

## Verification

Phase 5 on automated evidence (rules.md → Workflow Rules): direct prime-report runs against stubs (current, 0.37.0,
failing `--version`, missing on macOS and Linux) and a `verify-run.sh` round, pass 6/6. Phase 8 round 1: 5 Light + Local
findings, all fixed in-phase; 34/34 harnesses green after the fixes. Not shown: a headless `/craft:prime` probe with
`--plugin-dir` (the agent relays the block unchanged).
