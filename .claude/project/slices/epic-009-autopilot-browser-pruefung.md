# Epic 009 — Autopilot browser check before hand-over

> Completed: 2026-12-31 (started 2026-12-17)
> Slices: 13/13 landed · worked slice by slice by hand, each committed directly on main
> Merge: trunk-based, no merge

## Vision

Twice an autopilot presented an epic as done while its UI had visible defects (easyBeleg epic-003, epic-010). Every
check was green, because Phase 5 by command (D35) tests function, not what the page shows, and no step looks at the
running UI before the human does. This epic closes that gap (roadmap F10). After each slice is built, an agent checks the
running UI in a browser (agent-browser, headless) against the plan's Expected, and against a design reference when one
exists, with the deviation stated. Findings loop back to the builder, and only a passed check lets the slice land. Once
all slices are on the epic branch, one check runs across everything the epic changed, and a helper makes a5 unreachable
without fresh evidence. Missing test data is named, never passed silently. Only then does the human get a compact
acceptance brief and the choice: watch the agent demo it, or click a list themselves. Then comes the merge question. In a
backend-only project, API / end-to-end tests take the browser check's place. Out of scope: replacing unit/backend tests,
a pixel-exact design diff with a configured tolerance, a project-level merge hook, and Claude in Chrome as a requirement
(it stays optional for the demo).

## Slices (13/13)

- [slice-111 — agent-browser-baseline](./slice-111-agent-browser-baseline.md) — `/craft:prime` names the real agent-browser source and warns below the minimum version
- [slice-112 — visual-check-design](./slice-112-visual-check-design.md) — every open question about the browser check decided as D44, with the entry that builds each answer
- [slice-113 — visual-measure](./slice-113-visual-measure.md) — `scripts/visual-measure.sh` measures a plan's pages for overflow per width and mode, with screenshots and `## Visual Evidence`
- [slice-114 — ui-checker](./slice-114-ui-checker.md) — the `ui-checker` agent judges the pages in `/craft:test` 5a before the human gets the demo
- [slice-115 — ui-checker-login](./slice-115-ui-checker-login.md) — the check runs behind a login: a session the human saves once, proven by a marker, an expired one stops it
- [slice-116 — visual-check-loop](./slice-116-visual-check-loop.md) — an autopilot slice with pages lands only on a passed check; Heavy findings loop back to the builder, three rounds at most
- [slice-117 — epic-visual-check-gate](./slice-117-epic-visual-check-gate.md) — the merge question only over a fresh check across the whole epic, or the human's acceptance
- [slice-118 — test-data-coverage](./slice-118-test-data-coverage.md) — the demo steps carry their data from planning on; missing data holds the plan gate
- [slice-119 — acceptance-demo](./slice-119-acceptance-demo.md) — an acceptance brief and the choice demo / click / skip before the merge question
- [slice-120 — stack-pack-ui-hooks](./slice-120-stack-pack-ui-hooks.md) — each stack-pack declares its UI paths; a page changed without being named holds the slice
- [slice-121 — seed-login](./slice-121-seed-login.md) — the check logs in by itself with the project's public, local seed account
- [slice-122 — demo-in-test](./slice-122-demo-in-test.md) — the demo choice in an interactive `/craft:test` 5a
- [slice-123 — demo-in-chrome](./slice-123-demo-in-chrome.md) — the demo in the human's own Chrome, when Claude in Chrome is connected

## Epic Decisions

- **The handover's finding, causes, decided flow, tool research and the decisions (`## Decided`, D44) live in
  `.claude/project/design/visual-check.md`** (2026-12-17) — the source handover (`handover/2026-12-17-autopilot-browser-pruefung.md`,
  untracked) translated into the project's design records, like epic-007's `lean-prime.md`.
- **This epic absorbs roadmap F10** (2026-12-17): F10's notes (check catalogue: widths 768 / 1024 / 1280 / 1920, light /
  dark, states, persisted UI state, build artefacts current; open decisions) are input for `visual-check-design`. Its
  roadmap row is updated when the epic closes. F10's "nothing is built before the owner approves the cut" is met: the user
  approved Vision and the seven-entry cut on 2026-12-17.
- **The flow is the user's decision** (2026-12-17): check per slice → epic check → only then the human, with a compact
  acceptance brief and the demo-or-click choice → then the merge question. Backend-only: API / end-to-end tests take the
  browser check's place. Unit and backend tests keep running.
- **`agent-browser` stays the one required browser tool; Claude in Chrome is optional for the demo, never a prerequisite**
  (2026-12-17, accepted with the Vision) — headless, usable from every subagent via Bash, isolated per `--session`;
  Claude in Chrome needs the user's running Chrome, a visible window and MCP tools the CRAFT agents lack.
- **The lock before a5 is mechanical, not prose** (2026-12-17, accepted with the Vision): a helper makes a5 unreachable
  without fresh evidence — a rule in memory or in a flow text did not hold (cause 2 of the design record).
- **The install-source fix goes into the epic's first slice**, together with the minimum version (user, 2026-12-17) —
  not a separate fix beforehand.
- **Login tension — resolved by slice-112 (D44, 2026-12-17):** F10's "login stays the human's, no credentials read or
  typed" versus the handover's project test account versus F14's declared dev file. Answer: the project's seed account
  (public, local) as it stands, otherwise a session the human saved once that agent-browser keeps outside the project
  (`--restore <project key>`, encryption key recommended — revised after review R1-1, a guarded `--state` file in
  `.craft/` would block the check itself); no real password read or typed, F14's dev file not used for this login.
- **`slice-visual-check` split into three entries** (user, 2026-12-18, planning slice-113): `visual-measure` (helper,
  evidence, plan field), `ui-checker` (the agent, interactive 5a, login) and `visual-check-loop` (autopilot loop, cap,
  landing lock in a3, the stop). Where D44 or the design record's `## Decided` names `slice-visual-check` as the
  builder, it means these three. *Why:* one slice would carry a helper, a new agent (six bound edits plus
  `test-model-enum.sh`) and the autopilot integration — too large a diff for one review.
- **`ui-checker`'s login split off into `ui-checker-login`** (user, 2026-12-18, planning slice-114). *Why:* agent, 5a,
  design reference and login together are as large a diff as the old `slice-visual-check`. Until `ui-checker-login`
  lands, 5a reads a block with a `login` line as `cannot-run` naming that entry, and the human decides. The whole login
  moves — the seed account (D44 → *Login*) included.
- **The seed account's form login split off `ui-checker-login` into a new entry `seed-login`** (user, 2026-12-19,
  planning slice-115). `ui-checker-login` builds restore only, with a required logged-in marker; for a seed account the
  human saves the session once like any other. *Why:* a form login needs its own grammar (login URL, fields,
  credentials) and a form-filling helper — as large as the rest of that slice. D44 → *Login* gets an amendment line.
- **`acceptance-demo` split: `demo-in-test` and `demo-in-chrome` are entries of their own** (user, 2026-12-25, planning
  slice-119). `acceptance-demo` builds the acceptance at a5 with agent-browser only. *Why:* a reviewable diff, and Chrome
  is a second path with other tools.
- **The epic's open decisions are D44** (slice-112, 2026-12-17) — `brainstorm-decisions.md` → D44 and the design
  record's `## Decided` section, one bullet per item with the entry that builds it. Plan the following entries from
  there.

## Open follow-ups

- **A live autopilot run on a UI project** (`claude --plugin-dir`) has not been shown: the builder's check loop and its
  `blocked` stop, a3's lock, the epic check before a5, the acceptance's `[D]` / `[M]` / `[S]` (slices 116, 117, 119, 120, 123).
- Not shown live either: `/craft:plan` step 3b asking about missing data and a planner's `missing:` step at the gate
  (slice-118); in the human's Chrome a login, a lost connection and the option left out without a connection (slice-123).
- B47 (roadmap): the demo data may be used up between checker, demo and human (slice-122 R1-7).
- slice-116: `returning` matches on the place only, so two different defects there trip the loop early (R1-4); a
  per-project `Visual-rounds` key for the cap of 3.
- slice-114 R1-3: a click or a dev server serving the project root can render a secret file into a screenshot.
- slice-115: the secrets guard's stages 1–2 read only the first word after the wrappers (from slice-106); harnesses leave
  per-session target files in `~/.agent-browser/`; `--cdp` / `--auto-connect` are covered by conduct only.
- slice-121 R1-3: a value that is only an uncommitted edit of the tracked seed counts as public.
- `test-model-enum.sh` and `test-reference-sections.sh` take 15–20 minutes on a loaded machine (slices 119, 120).
