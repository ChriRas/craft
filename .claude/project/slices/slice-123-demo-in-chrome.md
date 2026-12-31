# Slice 123 — demo-in-chrome

> Completed: 2026-12-31
> Commits: b9bc574..aa87c4e (direct on main) · epic-009 (autopilot-browser-pruefung), entry `demo-in-chrome` · D44 (amended)

## What

With Claude in Chrome connected, the human can watch the demo in their own Chrome: in `/craft:test` 5a after the visual
check, and at the acceptance of an autopilot run's end (`[M]`). The tab stays open, so they click on right there. Without a
connection only this one option is missing.

## Why

`agent-browser` stays the one required browser tool; Chrome is the more convenient demo. No recording, because Chrome offers
only a GIF of the newest 50 frames that may show account data. The human logs in, because autofill doubled typed input
before. The agent opens only addresses the plan names — a rule in text, enforced by no script.

## Walk-through

The visual check is done and the server runs. CRAFT asks for connected browsers and only then offers the option. The agent
opens a new tab, says per step what it does and what must show, and judges it by a screenshot. Something missing halts the
demo and the choice is asked again. Tab and server stay open until "How was it?" or the merge question is answered.

## Decisions

- **Offered at both places, one description** (user, 2026-12-31) — `/craft:test` 5a and `a5-acceptance` read
  `demo-drive-chrome`; a section of its own because start, step and stop differ from `demo-drive` and a reference section
  holds at most 3,900 bytes.
- **Only when connected, never a prerequisite** (D44) — the tools missing, or no connected browser, means the option is not
  shown; `agent-browser` stays the one required browser tool.
- **No recording** (user, 2026-12-31) — Claude in Chrome records a GIF only, exported as a browser download, its newest 50
  frames, and it can show account data. The agent says beforehand that nothing is recorded; `demo.webm` stays with the
  other demo.
- **The human logs in** (user, 2026-12-31) — on a login page the agent waits, and never types a password, not even the seed
  account's: Chrome's autofill doubled a typed e-mail in the easyBeleg session.
- **Tab and server stay open after the demo** — clicking on is what this demo has over the other one. The server ends where
  it ends today: 5c's answer, or the merge question's.
- **Only the hosts of the plan's pages** — the user's Chrome carries their real sign-ins, and no allowlist script stands
  between the agent and the MCP tools as `visual-browser.sh` does for the other demo; the rule is text only (known limit).
- **A dialog or a lost connection halts the demo** — a halted demo is never a shown one; the choice is asked again.
- **Facts checked 2026-12-31** (https://code.claude.com/docs/en/chrome): new tabs, the browser's login state is shared, a
  JavaScript dialog must be dismissed by hand; use by subagents or under `-p` is not stated — the main session drives.
- **The result is judged by a screenshot, not by `read_page`** (found in the Phase 5 demo, 2026-12-31) — the element tree
  listed an invoice the filter had hidden, so a demo reading only it could call a broken filter shown.
- **Phase 5 evidence** (2026-12-31, the user watched, `[W]`) — a real demo in the user's Chrome on a localhost page, in a
  new tab: a prefilled filter cleared and typed, a button clicked, both effects seen; a missing link halted it at step 3;
  tab and server still answered until the answer. Not shown: a login by the human, a lost connection, `[M]` in a real
  autopilot run, the option left out without a connection.
- **`Depends-On: []`** — slices 111–122 have landed.

## Commits

- `b9bc574` — feat(test): offer the demo in the human's own Chrome
- `6ccafc8` — docs: record the demo in the human's own Chrome
- `aa87c4e` — chore(plans): bump slice counter to 124

## Follow-ups

- None from the review: round 1 had eight Light findings, all fixed in-phase.
