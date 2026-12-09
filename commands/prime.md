---
description: Session-start context loader. Checks tools, loads project knowledge, validates Rules ↔ State, lists active slices, and recommends the next action. Auto-runs on SessionStart when the project is onboarded.
allowed-tools: ["Bash", "Read", "Glob", "Grep"]
---

# /craft:prime — Load Project Context

Bring a fresh session into the project: tools, project knowledge, drift, active slices, the next step. The checks run in
`scripts/prime-report.sh`; its rules and every offer live in `references/prime.md` (plugin root), read one section at a
time — never the whole file.

## Pre-flight

1. Call `mcp__plugin_context-mode_context-mode__ctx_stats`. Note its version, `ok` (it answered), or `missing`. An outdated
   version → suggest `/ctx-upgrade`, go on. From here on, large output goes through context-mode.
2. `.claude/project/intent.md` missing → print `Project not onboarded — run /craft:onboard to set up project knowledge.` and
   stop. `.claude/project/rules.md` missing → say so, recommend `/craft:onboard`, stop.

## Procedure

1. **Run the report.** Resolve `<helper>`: `${CLAUDE_PLUGIN_ROOT}/scripts/prime-report.sh`; else
   `<project-root>/scripts/prime-report.sh`, only when `<project-root>/.claude-plugin/plugin.json` names `craft`. Neither →
   `⚠ prime-report.sh not found — reinstall the CRAFT plugin`, stop. Run it once:

   ```
   bash "<helper>" --project "<project-root>" --plugin-root "${CLAUDE_PLUGIN_ROOT}" --context-mode <version|ok|missing>
   ```

   Exit 20 → print its output unchanged — the `✗` lines and any note below them — and stop (no marker). Exit 2 → show its `ERROR=`, stop.
2. **Load context**, in parallel: `skills/senior-developer/SKILL.md` (baseline, stays active) and the
   index, `bash "<helper's dir>/knowledge-index.sh" --project "<project-root>"` (fails: `references/prime.md` → Error
   Handling). Read no knowledge file whole: keep the `HEADING=` lines; read a section by its range in pieces of ~50 lines
   (`Read` offset / limit). `SECTION=` text (Tabus, Code Conventions) stays loaded; read each `SECTION_RANGE=` now. Slots:
   read rules.md's `## Stack & Tools` and intent.md's title. CLAUDE.md is in the session already.
3. **Relay the block.** Print every line before the first `ACTION=` unchanged, in order — the slice section and its
   recommendation included — and replace each `SLOT=` line:
   - `SLOT=project` → `✓ Project: <name from intent.md or the directory> (<stack tags from rules.md>)`.
   - `SLOT=drift` → check each verifiable rule in `rules.md` (`## Stack & Tools`) against the project's files (manifests,
     CI configs): `✓ Rules ↔ State drift check: clean`, or `⚠ N drifts` after the colon with one indented
     `⚠ Rules say <X>, State shows <Y>` per drift. A missing manifest is no drift: `⚠ Drift check incomplete — no
     <manifest> to verify <stack> rules against. Re-run /craft:prime after <install command>.` Report, never correct.
   - `SLOT=baseline` → `✓ Senior-Developer baseline loaded`.

   The `✓ Language:` line's `chat=` is the language you converse in for the rest of the session (`system`: the
   system language).
4. **Act on each `ACTION=<id> ANCHOR=<anchor>`** after the block, with its `DATA=<id> <KEY>=<value>` lines. Read only that
   section of `references/prime.md`:

   ```
   awk -v a='<anchor>' '$0 ~ "craft:anchor " a " " {f=1; next} f && /craft:anchor / {exit} f && /^##+ / {if (h++) exit} f' "${CLAUDE_PLUGIN_ROOT}/references/prime.md"
   ```

   (in CRAFT's own repo `<project-root>/references/prime.md` when the plugin root is unresolved) and follow it. A plugin-root
   placeholder in that text is not filled in: use `${CLAUDE_PLUGIN_ROOT}`, and the helper path `DATA` names. An offer is
   Level 1: ask it as that section says and run the named helper's `--apply` only on a yes. `print-cleanup-hint` → print
   `CMD` as its own code block after the block.
5. **Mark the session primed** — only after a successful prime: `mkdir -p .claude/plans && touch .claude/plans/.primed`. An
   abort writes no marker, so the ensure-primed gate re-primes next time.

To explain a `⚠` line, read only its step's section of `references/prime.md` (`grep -n '^### 4d\.'`, then offset / limit).

## What This Command Does NOT Do

- It does **not** correct drift, fix the profile or install tools — it reports. Every write is an offer, Level 1.
- It does **not** start work; the recommendation is the human's to follow.
