# Slice 099 — reference-sections

> Completed: 2026-12-10
> Commits: a249cfa..235bc2a (direct on main) · epic: [epic-008 — Lean commands](./epic-008-lean-commands.md)

## What

Every lean command reads its detail rules through one shared reader, `scripts/reference-section.sh <file> <anchor>`,
which prints exactly one anchored section of `references/<command>.md`; `scripts/test-reference-sections.sh` holds every
reference file to one format — anchors unique and directly above a heading, each section at most 3,900 bytes, no
exemption. `/craft:prime` is its first user.

## Why

- Epic-008 turns execute, commit, review, onboard and the workflow skill into lean routers; each would otherwise carry an
  awk line of its own — seven untested copies of one parser.
- context-mode cuts any one tool output above about 4 KB; a section cut short loses the rule the command came for, so
  the limit holds for every section, measured in bytes.
- Walk-through: `prime-report.sh` prints an `ACTION=` line with an anchor; prime.md runs the reader with
  `references/prime.md` and that anchor; the reader blanks the example regions (`example-regions.sh`), finds exactly one
  anchor line, checks that a heading follows, and prints that heading and everything up to the next heading or anchor —
  or one `ERROR=` line. A headless probe (`claude -p "/craft:prime" --plugin-dir`, a fresh project without the
  gitignore block) showed the agent reading its offer through the reader.

## Decisions

- **The boundary stays prime's** — a section ends at the next heading of any level, the next anchor or the end of the
  file. *Why not* the next heading of the same level: `#### 4h. Removing the tap` must stay out of the statusline offer
  (slice-096 R1); a mode longer than one section becomes several anchors, read in order.
- **Which anchors a command must have stays in that command's harness** (user) — the shared harness checks only the
  format of every reference file. *Why not* one central list: it would be a copy of what each command's script prints.
- **No size exemption** — `tool-health` is tightened instead of exempted, every rule kept: one format for every section,
  and `/craft:onboard` borrows the section whole and runs its probes from it. This supersedes slice-096's "the reference
  sections stay verbatim" for `tool-health`. *Why not* keep the exemption: prime never reads the section on an abort, but
  onboard does, and a cut there loses rules it needs. The review (R1-1) caught a first trim that dropped the helper's
  plugin-root path; it is now pinned.
- **Reader output drops trailing blank lines and CRs** — identical to prime's old awk line for every section of
  `references/prime.md`, which kept them. *Why not* byte-for-byte: an agent gains nothing from them.
- **`LC_ALL=C` in the reader** — the harness's `/bin/bash` 3.2 run showed `[a-z]` matching capitals under a collating
  locale. *Why not* an explicit character list: the locale fix covers the awk ranges too.

## Commits

- `a249cfa` — feat(scripts): add reference-section.sh — one reader of an anchored reference section
- `4a1cfa4` — feat(commands): read prime's reference sections through the reader
- `6a00a20` — docs: describe the reference-section reader
- `235bc2a` — docs(design): add the lean-commands design record (epic-008)

## How (Diagram)

```mermaid
sequenceDiagram
    participant P as commands/prime.md
    participant S as prime-report.sh
    participant R as reference-section.sh
    participant E as example-regions.sh
    participant F as references/prime.md
    P->>S: run the checks
    S-->>P: status block + ACTION=… ANCHOR=<a>
    P->>R: <file> <a>
    R->>E: blank / report (fences, comment blocks)
    R->>F: find the one anchor, heading below
    R-->>P: the section (or ERROR=)
    P->>P: follow it — ask the offer (Level 1)
```
