# UI Hooks — Bash

Where this stack keeps what a page shows. Planning reads it for the visual and demo blocks, the visual lock matches the
paths against a slice's diff. The grammar is defined once, in the header of `scripts/ui-paths-state.sh`.

<!-- craft:ui -->
- ui :: none
- assets :: none
- seed :: none
- layout-test :: none

## Notes

- A script has no page: its effect is checked by command (the verify block). A project that also ships pages declares the
  pack of the stack that renders them.

## Sources

> As of: 2026-12-27

- The pack's own scope (`SKILL.md`): scripts and command-line tools.
