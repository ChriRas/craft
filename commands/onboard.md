---
description: One-time project onboarding — bootstraps `.claude/project/` for fresh projects or migrates an existing `.claude/` setup. Detects existing content automatically and switches to migration sub-path.
allowed-tools: ["Bash", "Read", "Write", "Edit", "Glob", "Grep"]
---

# /craft:onboard — Set Up the Project for the Workflow

## Purpose

Get a project ready for the 9-phase workflow. Two distinct sub-paths share one entry point:

- **Greenfield path** — `.claude/project/` does not exist. Scan the repo, draft project knowledge files dialogically, validate.
- **Migration path** — `.claude/` exists with prior content (commands, agents, skills, CLAUDE.md). Classify each asset, move conflicts to `_legacy/`, split `CLAUDE.md` into `intent.md` / `rules.md` / `roadmap.md`.

This command is a **durable-state mutation** and follows the Pre/Post-Assertion pattern documented in `skills/workflow/SKILL.md`. Refer to that skill for the knowledge model (State / Intent / Rules); the migration classification scheme is described in `references/onboard.md` → `migration-inventory`.

The procedures of both modes, the shared sub-procedures, the post-assertions, the output and the error table live in
`references/onboard.md`; this command detects the mode, runs the checks every run needs, and reads the sections its
mode needs (`## Sections`).

---

## Pre-flight

> **Its own reference, borrowed steps from `references/prime.md`, and the plugin root.** This command follows its
> procedures in `references/onboard.md` (`## Sections`) and steps of `references/prime.md` — prime's reference,
> slice-096 — (Pre-flight Step 1 here = its `tool-health` section; step 4f in the Local-State Gitignore sub-procedure =
> its `local-state-gitignore` section; step 4h in the Statusline Tap sub-procedure = its `statusline-tap` section; step 4i
> in the Secrets Setup sub-procedure = its `secrets-setup` section — the
> same names as onboard's own, so give the file with the anchor) by reading those files. Claude Code fills in the plugin-root placeholder (a dollar sign and braces
> around `CLAUDE_PLUGIN_ROOT`) only in the command it loaded, never in a file read with `Read`, and
> the Bash tool does not export it as a variable. Wherever a text read from either file shows that
> placeholder, use the plugin root **`${CLAUDE_PLUGIN_ROOT}`** instead — that path was resolved
> when this command loaded. Leave a helper lookup to the placeholder unresolved and it reports the
> helper as not found.

### Step 1 — Tool health (strict)

Read prime's **Pre-flight Step 1** — the `tool-health` section of `${CLAUDE_PLUGIN_ROOT}/references/prime.md`, through
the reader `## Sections` names — and follow it exactly — probes (a) and (b), the missing-tools table and the helper outcomes (`scripts/check-toolchain.sh`): collect every missing tool first, then abort once with all messages.

### Step 2 — Detect mode

- `Glob` `.claude/**/*` to detect prior content.
  - Any matches (other than `.claude/project/` itself) → **migration mode**.
  - No matches → **greenfield mode**.

Mode is informational at this stage; the Pre-Assertions decide whether onboarding may proceed at all.

---

## Pre-Assertions

Run all three. Any failure stops the command before any file is touched.

### A1 — Inside a git working tree

```
git rev-parse --show-toplevel
```

If non-zero exit → abort:

```
This directory is not a git repo. Onboarding writes files that should be
version-controlled. Initialize a git repo first (`git init`) or move to an
existing repository.
```

### A2 — Not already onboarded

`Read` `.claude/project/intent.md`.

- If the file exists and is non-empty → abort:

  ```
  Project is already onboarded. Run `/craft:prime` to load context, or
  `/craft:intent-update` to revise intent.
  ```

  No mutation occurs.

- If the file exists but is empty, treat as not-onboarded (proceed).

### A3 — Templates available

The plugin must ship the templates and base preset this command writes from. Confirm `Read`-ability of:

- `${CLAUDE_PLUGIN_ROOT}/templates/intent.md.template`
- `${CLAUDE_PLUGIN_ROOT}/templates/rules.md.template`
- `${CLAUDE_PLUGIN_ROOT}/templates/roadmap.md.template`
- `${CLAUDE_PLUGIN_ROOT}/templates/claude-md-index.template`
- `${CLAUDE_PLUGIN_ROOT}/templates/craft-profile.md.template`
- `${CLAUDE_PLUGIN_ROOT}/templates/profiles/balanced.md` (base preset + the `[D]` fast-defaults source)
- `${CLAUDE_PLUGIN_ROOT}/templates/profiles/careful.md` (guided preset-name matching)
- `${CLAUDE_PLUGIN_ROOT}/templates/profiles/autonomous.md` (guided preset-name matching)

If any template is missing → abort: *"Plugin templates missing at `<path>`. The CRAFT install may be corrupted — re-install the plugin and re-run /craft:onboard."*

Then run the procedure of the detected mode, the shared sub-procedures its steps name, and the post-assertions —
each read from `references/onboard.md` as `## Sections` lists them.


---

## Sections

The procedures live in `references/onboard.md`, one anchored section each. Read each whole, right before you run it,
and follow it — one section per call: two in one output pass context-mode's ~4 KB cut and arrive cut off.

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/reference-section.sh" "${CLAUDE_PLUGIN_ROOT}/references/onboard.md" <anchor>
```

In CRAFT's own repo, with the plugin root unresolved, `<project-root>/` for both. A plugin-root placeholder inside a
section is not filled in: use `${CLAUDE_PLUGIN_ROOT}` (the Pre-flight note). `ERROR=` → `grep -n 'craft:anchor <anchor>'`
in that file, then `Read` offset / limit through the section's heading to the next heading or anchor.

First, in both modes:

- `error-handling` — the situations that change a step

Greenfield mode, in order:

- `greenfield-scan` — steps 1–3: dialogic depth, heuristic scan, dialogic clarification
- `greenfield-write` — steps 4–5: write the project files, drift validation

Migration mode, in order:

- `migration-inventory` — steps 1–2.5: inventory, report, plugin-already-provides collisions
- `migration-confirm` — steps 3–4: confirm by class, final preview, execute
- `knowledge-split` — step 4's knowledge-split sub-procedure
- `migration-index` — steps 5–6: the `CLAUDE.md` index, drift validation

The shared sub-procedures — read one when a step says to run it (greenfield step 2 reads the detection table of
`stack-pack-detection` for its candidate):

- `stack-pack-detection` — Stack-Pack Detection: the detection table and the proposal
- `language-config` — Language Config
- `profile-config` — Profile Config, Step 1: fast defaults or guided
- `profile-knobs` — Profile Config, Step 2, knobs 1–4 (guided path only)
- `profile-knobs-continued` — Profile Config, Step 2, knobs 5–7 and the cross-field rule (guided path only)
- `profile-preset` — Profile Config, Step 3: hold the values, name the preset
- `permission-allowlist` — Permission Allowlist
- `local-state-gitignore` — Local-State Gitignore
- `statusline-tap` — Statusline Tap
- `secrets-setup` — Secrets Setup: secret files and dev access

Both modes, at the end:

- `post-assertions` — P1–P5, run after the procedure
- `output-format` — the closing output: success, partial, or aborted (read it too when the user cancels mid-procedure)

---

## What This Command Does NOT Do

- It does **not** install missing tools — only checks them.
- It does **not** decide architectural questions for the user. The dialogic clarification asks; the user answers.
- It does **not** delete legacy files. Migration moves them to `_legacy/` for human review.
- It does **not** silently overwrite an existing `intent.md` or `rules.md`. A2 refuses to proceed in that case.
- It does **not** auto-rollback on post-assertion failure. Partial state is surfaced for human reconciliation.
