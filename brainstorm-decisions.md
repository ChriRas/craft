# Plugin Brainstorm — Decisions & Open Questions

> Working artifact for the design of a Claude-Code-Plugin package that wraps the user's universal coding workflow (based on Benjamin Thorstensen's 8-Phase Loop + brainstorm/grill-me skills + existing real_live_projekt setup).
>
> Status: brainstorm in progress (Progressive Flow + Question Storming → First Principles). Reset-safe: a fresh agent can resume from here.

---

## 1. Session Setup (frozen)

| | |
|---|---|
| **Topic** | Architecture of a Claude-Code plugin package for the user's universal coding workflow |
| **Outcome** | Ready-to-use plugin/skill set as basis for new & existing projects, actively guiding through the 8 phases, enforcing universal working rules — language- and stack-independent |
| **Core principle** | **Universality with constant control** — same workflow, same control surface, whether Shell script or Laravel monolith |
| **Distribution** | Claude-Code plugin (user-wide, updatable) + project-local `.claude/` overrides (two-tier model) |
| **Language** | Commands / Skills / Agents written in English; user interaction in German |
| **Tool assumptions** | context-mode, agent-browser, git/gh expected; plugin checks at start and warns gracefully if missing |
| **Audience** | Primary: the user. Architecture stays team-capable. |
| **Model strategy** | Optimize for Claude Code first; keep workflow content as portable Markdown, invocation mechanics CC-specific → later port = swap shell, keep content |
| **Session energy** | Mixed: divergent exploration first, then convergent decisions |

---

## 2. Question Inventory (frozen, 16 questions)

### Cluster A — Persistence & Knowledge
- **A1** How do we store project data / project summary for the agent?
- **A2** How do we handle plans?
- **A3** What happens when a plan is done?
- **A4** What can serve as an information source — plans, code, git commits?

### Cluster B — Control & Autonomy
- **B1** How do we honor user preferences (e.g., review approval)?
- **B2** How much autonomy does the agent get during the loop?

### Cluster C — Scale & Cognitive Load
- **C1** How do we parallelize the loop across project parts?
- **C2** How do we prevent mental overload for the user?

### Cluster D — Code Hygiene
- **D1** How do we handle refactoring?
- **D2** How do we handle tests / test adjustments?

### Cluster E — Migration / Legacy
- **E1** What if agent-based development has already happened in the project?
- **E2** Who wins — existing process or our workflow? How do we override?

### Seeds 4–10 (cross-cutting)
- **S4** What happens if the user stops the agent mid-phase? How is state recovered?
- **S5** When human & agent disagree on facts — who wins by default? How is dissent communicated?
- **S6** Plugin lifecycle — how do plugin updates avoid breaking in-flight slices?
- **S7** How does the agent autonomously verify a bug fix and avoid endless loops?
- **S8** What *is* a "vertical slice" for a shell script vs. a library vs. a full-stack web app — universal definition or profile-specific?
- **S9** Cross-slice memory — what knowledge must survive after slice MDs are deleted?
- **S10** Pacing & interrupt etiquette — when may/must the agent interrupt the user?

---

## 3. Decisions (so far)

### D1 — Three-Layer Knowledge Model

| Layer | Content | Ground truth | Persisted in |
|---|---|---|---|
| **State** | What exists | Code / git / configs | Not duplicated — read on demand |
| **Intent** | What we want & why | Human-authored (or dialogically built) | `.claude/project/intent.md` |
| **Rules** | Operational distillation: short, human-readable rules | **Derived** from State + Intent, but **materialized** as a first-class doc | `.claude/project/rules.md` |

**Rules discipline:** `prime` (or equivalent session-start command) validates Rules against State on every run and reports drift. This prevents Rules from going stale, which is the only justification for keeping a derived layer.

### D2 — File Layout

- `.claude/project/intent.md` — Intent (separate file)
- `.claude/project/rules.md` — Rules (separate file)
- `CLAUDE.md` — index/reference only; **does not duplicate content** of intent.md / rules.md

### D3 — Conflict Resolution Policy (A4a)

Assumption: `prime` has just validated Rules ≡ State.

| Conflict | Default winner | Agent autonomy |
|---|---|---|
| **State vs. Intent** | **Intent** | Agent builds toward Intent autonomously — that is the purpose of the loop |
| **Rules vs. State** | **Rules** | Agent corrects State autonomously (e.g., convert PHPUnit → Pest); Rules are canonical after `prime` validation |
| **Rules vs. Intent** | **Rules** by default — **but**: if the human sets a session/slice Intent that breaks a Rule, the agent must **detect, flag, ask** |

### D4 — Three-Stage Rule Override

| Stage | Scope | Persistence | Example |
|---|---|---|---|
| **1. Bend** | Single exchange / single action | None — forgotten after | "Push without Pint this once, it's a README typo" |
| **2. Override** | **Slice-scoped** (Phase 3 → 8 of one slice) | Recorded in the slice plan under "Active Rule Overrides"; **Phase 8 cleanup deletes it** | "During migration-slice 5, direct main pushes allowed" |
| **3. Repeal** | Permanent | Edit `rules.md`, optionally justify in `intent.md` | "We drop Pint in favor of Rector-format" |

**Agent UI on detected conflict:** explicit prompt with the three options + cancel; agent never silently bends a rule.

### D5 — Update Responsibility for intent.md / rules.md (A1b)

**Principle:** Human keeps control. Agent proposes, human confirms, never silent mutation.

| File | Trigger | Mechanism |
|---|---|---|
| **`rules.md`** | `prime` drift detection OR Stage-3 Repeal | Agent shows proposed diff → human confirms |
| **`intent.md`** | Explicit `/intent-update` command OR Phase 6 Recap surfaces architectural insight | Dialogic ("Phase X learned Y — promote to intent?") |
| **Both** | Never silently mutated in Phase 8 — cleanup stays mechanical, semantic updates stay explicit |

### D6 — File Schemas (A1c)

Both files **stay under ~80 lines**. They are loaded on every `prime`; token cost is the filter.

#### `.claude/project/intent.md`
- **Product Vision** (1–3 sentences)
- **Active Goals** (one-liners)
- **Architectural Decisions** (with `Why not <alternative>` line)
- **Non-Goals** (explicit out-of-scope)
- **Open Questions** (cross-slice product questions)

**Rule:** No verifiable/operational instructions in `intent.md` — those belong in `rules.md`.

#### `.claude/project/rules.md`
- **Stack & Tools** (language, test framework, linter, static analysis, package manager)
- **Workflow Rules** (verifiable conditions, e.g. "tests green before commit")
- **Code Conventions**
- **Tabus** (anti-patterns, hard noes)
- **Deployment** (branch model, release tagging, deploy commands) ← lives here as a section, not separate file

**Rule:** Every rule must be **verifiable against State** — otherwise it's an Intent (convention-in-the-making), not a Rule.

#### `.claude/project/roadmap.md` (separate file)
Long-term phases / releases / milestones. Lives outside `intent.md` so the Intent stays compact.

### D7 — Plan Lifecycle (A2)

#### Directory structure
```
.claude/plans/
  slice-NNN-<slug>.md        # one file per active slice
```

- **No `active/` or `done/` subdirs.** What's in the directory IS active. What's gone is done.
- **Slice ID schema**: `slice-NNN-<slug>` (continuous numbering, slug for human readability).
- Parallel slices supported by design (multiple files coexist).

#### Plan file schema
```markdown
# Slice NNN — <Title>

> Status: planning | implementing | testing | review | committed
> Slice-ID: slice-NNN
> Started: <ISO-date> | Phase: <3-8>

## Goal
<one sentence: definition of "done" for this slice>

## Vertical Slice Definition
<which layers this slice spans — stack-specific or universal>

## Test Strategy
<how we know it works — defined BEFORE Phase 4>

## Sub-Tasks
- [ ] <task>

## Active Rule Overrides (Stage 2)
<empty by default; filled when a Stage-2 override is active for this slice>

## Decisions Made During This Slice
<architectural / product decisions to harvest into intent.md or slice archive>
```

#### Lifecycle by phase
| Phase | Plan state |
|---|---|
| 3 | Plan created dialogically (Grill-Me style), status `planning` |
| 4–5 | Status `implementing`/`testing`, sub-tasks checked off |
| 6 Recap | Recap captured **directly as slice archive entry** (see D8) — no separate Recap section |
| 7 Refactor | Sub-tasks extended with refactor items if needed |
| 8 Cleanup | Agent prompts: "Promote these Decisions to `intent.md`?" → human confirms → plan file deleted, archive entry remains |

#### Edge case (S4: mid-slice abort)
Aborted slice's plan stays in the directory; `prime` detects stale slices and asks: "Slice NNN open since X days — resume or discard?"

### D8 — Slice Archive on Cleanup (A3) — *Path A: consolidated*

**No separate `recaps.md`.** Phase 6 Recap produces directly the slice archive entry; that file IS the Recap and the Decision Log.

#### Archive location
```
.claude/project/slices/
  slice-NNN-<slug>.md
```

Agent **may read** this directory — by construction, its contents do not go stale:
- *What* is historically true (past tense).
- *Why* remains valid as the original justification, even if later revised by a newer slice.
- *Commits* are canonical immutable references.

The implementation details (sub-tasks, failed attempts, test specifics) are pruned during Phase 6 → they live in code/commit.

#### Slice archive schema
```markdown
# Slice NNN — <Title>

> Completed: <ISO-date>
> Commits: <first-hash>..<last-hash> (PR #<n>)

## What
<1–2 sentences: what happened>

## Why
- <product / architectural reason>

## Decisions
- **<Decision>** — <reasoning>. *Why not* <alternative>: <one line>

## Commits
- `<hash>` — <commit subject>
- `<hash>` — <commit subject>

## How (Diagram)  ← optional, only for complex slices
<text or mermaid diagram of how the slice's pieces interact>
```

**Consequence:** A4c (separate Decision Log) is **resolved by D8** — the Decision Log is the slice archive, emergent from Phase 6/8.

### D9 — Commit Message Convention (A4b)

**Conventional Commits + `Slice:` footer.**

#### Format
```
<type>(<scope>): <imperative description>

<optional body — what and why, not how>

Slice: slice-NNN
```

- `type` ∈ `feat | fix | refactor | test | docs | chore | perf | build | ci`
- `scope` optional (e.g. `pwa`, `api`, `admin`)
- Footer **always** when working in a slice
- No separate `Phase:` footer — `type` already signals phase (`refactor` ≈ Phase 7, `test` ≈ Phase 5, `feat`/`fix` ≈ Phase 4)

#### Enforcement
**Recommendation only, not blocking.** Real software development is non-linear; the agent suggests a corrected message when format diverges but never blocks a commit on style alone.

#### `/commit` command behavior
1. Read active slice plan from `.claude/plans/` → know `slice-NNN`
2. Analyze uncommitted changes → suggest `type(scope)`
3. Map to sub-tasks → propose atomic commit split
4. Inject `Slice:` footer automatically

#### Why this is strong
| Property | Benefit |
|---|---|
| Standard format | Works with `semantic-release`, changelog tools, GitHub UI, no custom tooling |
| `type` carries phase signal | Agent reconstructs phase distribution per slice via `git log --grep "Slice: slice-NNN"` |
| Footer reverse-traces | One grep recovers full slice history |
| Body stays free | Reasoning fits in, no structural straitjacket |

---

### D10 — Universal Vertical Slice Definition (S8)

> A **Vertical Slice** is the smallest code change that realizes a complete **use-case path** from an **external trigger** (user click, CLI invocation, API call, event, file drop) to an **observable effect** (UI update, stdout, response, state change, output file) and is **end-to-end testable**.

**Four defining properties:**
1. End-to-end testable (test runs from outermost entry gate to outermost exit gate)
2. Standalone-experienceable (delivers clear new caller-value)
3. Minimal (no speculative scaffolding for "the day after tomorrow")
4. Self-contained (could be merged without anything else waiting)

### D11 — No Profile System

The plugin does **not** ship hard project-type profiles (`web | cli | library | …`). The universal definition + a reference table of trigger/effect examples is enough. Phase 3 (Planning) commands are dialogic: they force three universal questions in every slice planning session:

1. **What is the trigger?**
2. **What is the observable effect?**
3. **How do we test it end-to-end?**

**Why not profiles:** Monorepos and mixed projects don't fit hard categories; less plugin maintenance; dialogic discovery is more robust than mechanical profile-matching.

### D13 — Four-Level Autonomy Taxonomy (Cluster B)

| Level | Name | Behavior | Typical actions |
|---|---|---|---|
| **0** | Ask-Always | Ask explicitly, wait for "yes" | Brainstorm answers, alignment questions, rules mutation, push/PR/deploy |
| **1** | Propose-Confirm | Propose, wait for confirmation | Plan creation, in-code architectural decisions, refactoring steps, commit messages |
| **2** | Auto-Notify | Act, then notify compactly at block boundary — pause/rollback possible | Code implementation inside the plan, test runs (if effectful), lint fixes |
| **3** | Auto-Silent | Act without interrupting | File reads, grep, single-file doc lookups, status checks |

### D14 — Phase × Action-Type Autonomy Matrix

#### Phase defaults
| Phase | Default | Reasoning |
|---|---|---|
| 1 Brainstorm | **0** | Consensus is the deliverable |
| 2 Alignment | **0** | Dialogic interview |
| 3 Planning | **1** | Agent drafts, human shapes |
| 4 Implementation | **2** | Code-writing in flow > friction |
| 5 Testing/UX | **1** | UX feel is human-centric |
| 6 Recap | **1** | Recap exists *for* human understanding |
| 7 Refactoring | **1** | Refactor can break — explicit |
| 8 Commit & Cleanup | **1** | Atomic split needs confirmation |

#### Action-type force-overrides (override the phase default in either direction)
| Action | Forced level | Reason |
|---|---|---|
| File read, grep, lint check, status poll | **3** | Pure information gathering |
| Code edit **inside** plan scope | Phase default (~2) | Standard flow |
| Code edit **outside** plan scope | **1** | Plan boundary is a contract |
| Test run / lint run | **3** | Read-only effect |
| `rules.md` / `intent.md` mutation | **0** | Sacred (see D5) |
| Git commit | **1** | Meaningful |
| Git push, PR, deploy | **0** | External, irreversible |
| Branch ops (local, non-destructive) | **2** | Recoverable |
| Branch delete, force-push | **0** | Destructive |
| Stage-3 Repeal | **0** | By definition |
| Stage-2 Override declaration | **1** | Negotiation |

#### Solves
- **S5** (human/agent disagreement on facts): forced Level 0 — agent shows evidence (file/line/commit), asks, never pushes.
- **S10** (interrupt etiquette): the level mix handles it.

### D15 — Bundling, Auto-Continue, Token Brake (Cluster B / C2)

#### Bundle boundary
- **Default:** end of a sub-task in the active plan.
- **Token brake:** if agent output exceeds **30k tokens** since the last bundle, force a bundle mid-sub-task (Dumb-Zone protection).
- **Mandatory bundle at phase end:** every phase transition produces an explicit status check.

#### Bundle format
```
✓ Sub-Task 3/7: <name>
   Changed: <file list>
   Test: <status>
   Level-3 silent ops: <one-line summary, e.g. "read 12 files, ran 3 lint checks">
   Next: Sub-Task 4/7 — <name>
   [continuing in 3s — type 'pause' to stop]
```

#### Continue behavior
- **Auto-continue with abort option** at Level 2 — otherwise Level 2 collapses into Level 1.
- User can interrupt mid-bundle (any input pauses).
- User can pre-empt: "pause after current sub-task" → agent stops at next bundle boundary.

#### Level-3 visibility
- **Not invisible.** Every bundle includes a one-line summary of Level-3 actions performed during the bundle (read files, lint checks, etc.) so the user retains traceability of "what the agent quietly did."

### D12 — Slice Granularity in Agent-Coded Development

**Boundary rule:** end-to-end testability defines the slice boundary. If the end-to-end test simulates the outermost user/caller action, it is **one** slice — independent of how many architectural layers it touches.

**Important insight:** Slice granularity is **mode-dependent**:
- **PM thinking** ≈ feature = one slice
- **Team development** ≈ usually split into 2 slices (frontend + backend) for parallel work
- **Solo agent-coding** = one slice (feature-shaped, not component-shaped)

The plugin's default is **agent-coding mode**: feature-shaped slices. A team-mode override (split frontend/backend per slice) could later become an explicit option, but is **not** the default.

---

## 4. Open Questions in Cluster A

**All resolved.** Cluster A is closed. S8 also resolved.

## 5. Open Questions Parked for Later Clusters

- **B1/B2** Autonomy levels per phase (override mechanics already touched this — continue from there)
- **C1/C2** Parallelization & cognitive-load policy
- **D1/D2** Refactoring & test-adjustment discipline
- **E1/E2** Migration from existing agent setups (relevant for `real_live_projekt`)
- **S4** Mid-phase abort recovery
- **S5** Fact-disagreement protocol (related to D3 but for non-rule disagreements)
- **S6** Plugin update safety while slice is in flight
- **S7** Bug-fix self-verification (from original transcript)
- **S8** Universal "vertical slice" definition
- **S9** Cross-slice knowledge persistence
- **S10** Interrupt etiquette

## 6. Project File Inventory (after Cluster A)

#### Persistent project knowledge (`.claude/project/`)
- `intent.md` — Vision, Goals, Architectural Decisions, Non-Goals (≤80 lines)
- `rules.md` — Stack, Workflow Rules, Conventions, Tabus, Deployment (≤80 lines)
- `roadmap.md` — long-term phases / releases
- `slices/slice-NNN-<slug>.md` — archived completed slices (Decision Log emergent)

#### Ephemeral working memory (`.claude/plans/`)
- `slice-NNN-<slug>.md` — active slice plan, deleted on Phase 8 cleanup

#### Project entry point (repo root)
- `CLAUDE.md` — index/reference to the files above; no duplicated content

### D16 — Three Entry Points (separated)

| Entry-Point | When | Frequency | Lives where |
|---|---|---|---|
| **Project tooling init** (env setup, deps, DB) | Once per machine/clone | Rare | **Project-local** `.claude/commands/` |
| **Workflow onboarding** (`/onboard`) | Once per project — when `.claude/project/` does not exist | One-time | **Plugin** |
| **Session prime** (`/prime`) | Every new chat / context reset | Frequent | **Plugin** |

**Why separate:** they solve different problems; merging would inflate `/prime` with conditional logic and feature-creep.

### D17 — `/prime` Mechanics

> Revised 2026-05-19: trigger semantics tightened; `/craft` entry-point added as Skill (see D23).

#### Trigger
**Auto via SessionStart-Hook — only in Craft-initialized projects.**
- If `.claude/project/intent.md` exists → hook fires `/prime` automatically.
- If not → hook stays **silent**. No nudge, no suggestion. The user opts in by invoking `/craft` themselves.
- User can always re-invoke manually (e.g. after editing `rules.md`).
- Rationale: projects without Craft involvement must remain unbothered; adopting Craft is a deliberate user action (consistent with the Human-Control principle).

#### What `/prime` does
1. **Tool health (strict)** — checks context-mode, agent-browser, git, gh. **Missing tools = abort with installation instructions.** Justification: token efficiency and reliability over graceful degradation.
2. **Auto-activate context-mode** for the session and ensure it is **current** (suggests/applies upgrade if outdated).
3. **Tool currency check** — verifies that integrated tools are usable at current versions; if outdated and breaking, abort.
4. **Load project knowledge** — reads `rules.md` + `intent.md` into context.
5. **Drift check** — Rules vs State; reports drift if any.
6. **Workflow status** — scans `.claude/plans/` for active slices + their phase/sub-task position.
7. **Stale-slice detection** — flags slices untouched for >N days, asks resume/discard.
8. **Recommended next action** — explicit "where do we continue" navigation:
   - active slice present → continue at its phase
   - aborted slice → ask resume/discard
   - none → ready for `/plan`

#### Example output
```
✓ Project: <name> (<stack summary>)
✓ Rules ↔ State drift check: clean | ⚠ <n> drifts (listed)
✓ Tools: context-mode ✓ (activated, v1.0.140), agent-browser ✓, git ✓, gh ✓

Active slices:
  → slice-NNN "<title>" — Phase X, Y/Z sub-tasks done
⚠ slice-MMM untouched for K days — resume or discard?

Recommended next: continue slice-NNN (Phase X)
  → /continue to resume, /plan to start something new
```

### D18 — `/onboard` Mechanics

#### Bail-out
If `.claude/project/` exists → abort, message "already onboarded, run `/prime`".

#### Mode choice (user picks at start)
Agent presents two paths explicitly; user decides:

- **Heuristic-first (fast)** — scan existing docs (`README.md`, `CLAUDE.md`, `PRD.md`) + manifests (`package.json`/`composer.json`/`Cargo.toml`/`*.sh`/…), draft `intent.md`/`rules.md` from heuristics, then ~3–5 dialogic clarifying questions for what heuristics can't infer (product vision, tabus).
- **Grill-Me-intensive** — full interview-style alignment (10+ questions) before any draft. **Recommended for new/greenfield projects** where the structure isn't yet in the head clearly.

Default suggestion: heuristic-first. User can always switch.

#### Outputs
- `.claude/project/intent.md`
- `.claude/project/rules.md`
- `.claude/project/roadmap.md` (if applicable)
- `CLAUDE.md` index entry added (or created) in repo root
- Drift check Rules ↔ State runs immediately, confirms green

### D19 — Self-Verification Protocol for Bugs (S7)

Asset shape: **Skill `self-verify`** (universal, language-independent) + **Command `/debug <bug-description>`** that uses it + separate **Command `/handoff`** for fresh-context restart.

#### `/debug` workflow

| Step | Autonomy | Action |
|---|---|---|
| 1 ALIGN | Level 0 | Dialogically capture bug: expected vs. actual. Append to slice plan under `## Bugs`. |
| 2 PROTOCOL | Level 0 | Agent proposes a **verification command + expected result + negative check**. User confirms before any fix attempt. Protocol nailed into slice plan. |
| 3 AUTONOMOUS LOOP | Level 2 + tightened token brake (15k instead of 30k) | Iterate up to **5 attempts**: hypothesize → edit → run protocol → log attempt → next. On success, exit and report fix + diff. |
| 4 ESCALATION | Level 0 | After 5 failed attempts: full attempt log, three suggested options (handoff, recap, re-negotiate protocol). |

#### Auto-trigger threshold
Agent self-offers `/debug` when it detects **≥2 fix attempts** for the same symptom in the active slice. Agent asks — never forces.

#### Configurability
Both numbers (`max-attempts: 5`, `auto-trigger threshold: 2`) are **overridable per project in `rules.md`** under "Self-Verification Settings".

#### Natural follow-ups (not separate decisions, just consequences)
- Verification protocol written into slice plan under `## Verification Protocols` — survives context resets, visible to next session.
- On successful fix, agent **proposes** promoting the ad-hoc verification command to a permanent regression test (user confirms).
- Bug fix commits follow D9 — `fix(scope): …` + `Slice:` footer.

#### `/handoff` — separate command
For cases of context-poisoning or stalled progress (not necessarily bug-related). Agent summarizes the current problem state (what tried, what didn't) into a designated handoff section of the slice plan; user starts a fresh chat, `/prime` reloads it, fresh agent picks up.

### D20 — Migration Strategy (Cluster E)

#### Core insight: Plugin = Shell, Project-local = Body
- **Plugin** provides the universal workflow shell (commands, navigation, autonomy, phase logic).
- **Project-local** keeps language/stack-specific specialist content (skills, agents, code-quality references).
- Plugin commands lazy-load project-local skills/agents at runtime.
- **Migration is replacement of the shell, not removal of the body.**

#### Trigger: `/onboard` with auto-detect
No separate `/migrate` command. `/onboard` detects whether `.claude/` already exists with content and switches to migration sub-path automatically.

#### Migration sub-path inside `/onboard`
1. **Detect** — scan existing `.claude/` structure.
2. **Classify** every asset into one of four classes:
   - **Universal conflict** (commands that overlap with plugin commands) → move to `.claude/commands/_legacy/`
   - **Specialist keep** (language/stack-specific skills and agents) → leave in place
   - **Knowledge-split source** (existing `CLAUDE.md`, `README.md`, `PRD.md`) → split into `intent.md` / `rules.md` / `roadmap.md`
   - **Project-local keep** (project tooling commands, allowlists) → leave in place
3. **Inventory report** to user — what was found and the proposed action per class.
4. **Confirm-by-class with override option** (Level 0) — user accepts a class wholesale or overrides specific items ("yes legacy all commands EXCEPT `init-project.md`").
5. **Execute** — moves, splits, generates `.claude/project/*.md`.
6. **Validate** — drift check Rules ↔ State, green confirmation.

#### Command naming: same names, no namespace
- Plugin commands use natural names (`/plan`, `/execute`, `/commit`, …).
- Claude Code's precedence (project-local wins) is **respected** — but after migration, the legacy commands are moved out of `commands/`, so plugin commands become active.
- A user who wants to keep a project-local variant can simply leave it in place; it will override the plugin automatically.

#### Concrete migration mapping for `real_live_projekt` (example, captured for later)

| Asset | Action |
|---|---|
| `commands/plan-feature.md`, `plan-backlog.md`, `plan-parallel.md`, `review-plan.md`, `execute.md`, `co-review.md`, `commit.md`, `prime.md`, `create-prd.md`, `create-rules.md` | → `_legacy/` |
| `commands/init-project.md` | keep (project-tooling init) |
| `agents/developer.md`, `agents/code-reviewer.md` | keep |
| `skills/developer/`, `skills/code-review/` | keep |
| `skills/agent-browser/` | open — keep project-local, OR promote to plugin universal skill |
| `CLAUDE.md` | split into `intent.md` + `rules.md` + `roadmap.md`; keep slim index in repo root |
| `CLAUDE-template.md` | → `_legacy/` (plugin ships its own template) |
| `settings.local.json`, `allowed-commands.md` | keep |

### D21 — Phase 5 Mechanics (User Testing)

> Extended by D44 (2026-12-17): for a slice with a UI, 5a runs the browser check before the human gets the demo.

Phase 5 is the only place the human exercises the artifact before Phase 6/7/8 progress. It cannot be skipped even if Phase-4 automated tests are green.

#### Sub-steps
| Step | Autonomy | Description |
|---|---|---|
| **5a Demo-Setup** | Level 1 | Agent prepares the artifact for hands-on: starts the server, prints the URL/command, lists concrete "try this" steps derived from the slice's trigger (D10). |
| **5b User-Exercise** | (Human) | User exercises the artifact. No agent intervention. |
| **5c Feedback-Capture** | Level 0 | Agent asks structured: **[W]orks → Phase 6 / [B]ug → trigger `/debug` / [U]X issue → iterate** |

#### UX-Issue handling
When user reports `[U]`: agent asks **directly** ("Was genau soll anders sein?") — never interprets autonomously. UX interpretation without explicit input is the largest pitfall.

#### Bug-found-during-Phase-5
Triggers D19 `/debug` flow automatically. Agent: "User reported bug — entering `/debug` mode for verification protocol."

#### Demo-Setup adaptation per project type
Phase 5a derives the demo invocation from the slice's recorded trigger (D10):
- Web app → URL to open
- CLI tool → command to run
- Library → minimal snippet using the new API
- Worker → how to trigger the job
- Pipeline → how to feed input

### D22 — Light-Sweep Decisions (Cluster D + C + S6 + S4 + Misc)

#### Phase 7 Refactoring
- Mandatory in every slice (Thorstensen "not later" discipline).
- Agent dialogically asks the three transcript prompts (Level 1).
- **Max 2–3 refactor items per slice.** Larger refactor = its own slice.

#### Tests
- Strategy defined in Phase 3 (D7).
- Phase 4 runs tests automatically (Level 3 silent unless red).
- Phase 5 = UX/human feedback, NOT functional tests.
- Phase 7 refactor breaks tests → fix tests in the same slice.

#### Parallel slices (Cluster C / C1)
- File structure supports it (multiple files in `plans/`).
- **Plugin does NOT orchestrate** parallel slices — one CLI session, one focus slice.
- `/prime` lists all active slices; user picks the focus explicitly.
- Parallelism = multiple worktrees or multiple sessions (user responsibility).

#### Plugin update mid-slice (S6)
- Slice plan frontmatter carries `plugin-version: <semver>`, set at Phase-3 start.
- `/prime` compares installed vs. slice-locked version; on mismatch, **warn but allow continuation**.
- No hard version lock — pragmatic over rigid.

#### Mid-phase abort (S4)
- `/pause` saves state, slice remains open.
- `/abort <slice>` asks confirmation (Level 0), **deletes** plan file by default (aborted slices have no archive value).

#### Phase 6 Recap format
- Plain-text What/Why/Decisions by default.
- Mermaid diagram only on complex slices (>3 modules/files); agent offers it, user decides.

#### Phase 8 Decisions Promotion Dialog
- Walks through each "Decisions Made During This Slice" entry.
- Per item: single-letter choice **[K]eep in archive / [I]ntent / [R]ules / [D]iscard**.
- Default for skipped entries: **K** (archive only) — no cognitive burden for trivial items.

#### agent-browser skill
- **Promoted to plugin** as universal skill (browser is stack-agnostic).
- Project can override locally if needed.

#### Multi-repo / Monorepo scope
- In-scope but not first-class.
- Monorepo: each sub-project runs its own `/onboard` → its own `.claude/project/`.
- Plugin assumes 1 repo = 1 project setup; not orchestrated across sub-projects.

#### Brainstorm / Grill-Me skills
- **Adopted 1:1** into the plugin (`skills/brainstorm/`, `skills/grill-me/`).
- Plugin provides commands `/brainstorm` and `/grill-me`.
- Phase 1 wraps `/brainstorm`; Phase 2 wraps `/grill-me`.

### D23 — `/craft` Single Entry-Point (Skill)

> Decided 2026-05-19, replaces the prior "short shim names" approach.

#### Asset shape
- **Skill** at `skills/craft/SKILL.md` with frontmatter `name: craft`, `user-invocable: true`.
- Because plugin name (`craft`) equals skill name (`craft`), Claude Code's namespace collapse exposes the skill as `/craft` — same pattern as `/context-mode`.
- **One asset only**: either Skill or Command, never both. The decision is Skill.

#### Why Skill, not Command
- Namespace collapse delivers the `/craft` short form natively.
- Body can carry both behavior (state-detection logic) and reference material (what each state means) without per-invocation token cost — loaded once, persists.
- Description field allows optional auto-activation triggers later without changing asset shape.

#### Behavior — state-aware dispatch
On invocation, `/craft` reads project state and offers exactly the actions valid for that state:

| Detected state | Marker | Offered actions |
|---|---|---|
| **Not onboarded** | `.claude/project/intent.md` missing | `/craft:onboard` only |
| **Onboarded, no active slice** | `intent.md` present, `.claude/plans/` empty | `/craft:plan`, `/craft:status`, `/craft:intent-update` |
| **Active slice in progress** | one or more `.claude/plans/slice-*.md` | `/craft:continue`, `/craft:status`, `/craft:pause`, `/craft:abort` |
| **Aborted/stale slice** | plan untouched >N days (per D17 stale-detection) | `/craft:continue` (resume), `/craft:abort` (discard) |

The user picks; `/craft` does not auto-execute. This preserves Human-Control.

#### Naming convention for sub-commands
- All sub-commands are addressed as `/craft:<name>` — `plan`, `execute`, `commit`, `debug`, `continue`, `pause`, `abort`, `handoff`, `onboard`, `test`, `refactor`, `recap`, `intent-update`, `status`.
- **No shim files** in `~/.claude/commands/`. Existing shims from the earlier short-name policy will be removed.
- Internal cross-references inside command/skill bodies and hooks must use the full `/craft:<name>` form to avoid collisions with Claude Code reserved names (e.g. `/plan` vs. Plan-Mode) and with project-local `commands/<name>.md` overrides (D20 migration scenario).

#### Spike closed (2026-05-20)
The `/craft` skill stub shipped in v0.1.0/v0.2.0 and is in active use. The three probes are no longer load-bearing — see D26 for the dropped follow-ups.

### D24 — Pre/Post-Assertions for Durable-State Commands

> Decided 2026-05-20, prompted by the `/craft:upgrade` design (v0.2.0).

#### What

CRAFT adopts a named **Pre/Post-Assertion pattern** for commands that mutate durable state outside the running session. The pattern is documented in `skills/workflow/SKILL.md` and applied selectively — never as ceremony.

#### Scope — required

- `/craft:onboard` — Pre: target directory is unowned by an existing CRAFT setup; Post: `intent.md` + `rules.md` both exist with valid frontmatter.
- `/craft:plan` — Pre: no in-flight slice already covers the requested feature; Post: slice plan file exists, frontmatter parses, sub-tasks section present.
- `/craft:commit` — Pre: working tree state matches expected, plan file present; Post: commit landed, plan file deleted, archive entry written.
- `/craft:abort` — Pre: plan file exists; Post: plan file gone.
- `/craft:upgrade` — already implemented in v0.2.0 as the reference implementation.

#### Scope — exempt

- Read-only commands (`/craft:status`, `/craft:prime`, `/craft`) — no mutation, no assertions.
- Phase-execution commands (`/craft:execute`, `/craft:test`, `/craft:refactor`) — open-ended code changes; assertions would be ceremonial.
- Pure-conversation commands (`/craft:brainstorm`, `/craft:grill-me`, `/craft:debug`) — no FS mutation.

#### Pattern shape

Each assertion is a discrete, named check. Failure stops the command with a loud message — never silent override, never auto-correction. This mirrors the `/craft:upgrade` template:

```
## Pre-Assertions
### A1 — <name>
<check>
On failure: <abort message, no mutation>

## Procedure
...

## Post-Assertions
### P1 — <name>
<check>
On failure: <warn loudly, surface to user, do not pretend success>
```

#### Why

- Aligns with `feedback-human-control`: durable mutations require explicit guardrails.
- Aligns with `feedback-recommendation-over-blocking`: strict only at the boundary of durable state changes, not for style.
- Mirrors context-mode's defensive pattern without adopting its build complexity.

#### Open

Retrofit existing durable-state commands in a separate slice — not blocking this decision.

### D25 — No MCP Server for CRAFT (for now)

> Decided 2026-05-20.

#### Decision

CRAFT stays **pure Markdown** — no MCP server, no build pipeline, no native addons, no runtime dependencies. Slice state remains derivable from `.claude/plans/*.md` files via `Glob` + `Read`.

#### Why

- CRAFT's USP is the "Plugin = nur Markdown" charm: zero install friction, forkable, contributor-friendly, debuggable by reading the files.
- Slice-state queries (active slices, phase, stale detection) are already fast enough at the scale we have observed.
- An MCP server would tilt CRAFT into context-mode's category — different tool, different value proposition.

#### When to revisit

Concrete performance pain (e.g., `/craft:prime` consistently >5s on a project with many slices, or cross-session state needs that can't be expressed in file frontmatter). Until then, do not speculatively design it.

#### What we do **not** do

- No build step, no `package.json` for the plugin root.
- No background process, no daemon.
- No SQLite or any other persistent index.

### D26 — Dropped Follow-Ups (Spring 2026 Cleanup)

> Decided 2026-05-20.

The following items were considered and explicitly dropped. Recorded here so future iterations of the project don't speculatively resurrect them without a fresh decision.

#### Dropped

- **D23 Probe 3 — Skill vs. project-local command shim precedence.** The `/craft` skill is in active use; the precedence corner case is not load-bearing. If a real-world collision ever occurs, deal with it then.
- **`/craft:upgrade` dogfood test.** v0.2.0 ships; we will validate the pull path naturally when v0.3.0 is cut. No dedicated dogfood slice required.
- **`/craft:prime` hybrid refactor (skill + hook + manual command).** Item 5 of `brainstorm-skill-shortname-pattern.md`'s "Folge-Schritte". The current `/craft:prime` command + SessionStart hook is sufficient; no observed need to convert it to a skill.
- **`prime` trigger mode (auto vs. manual) banking as a formal decision.** Already settled in practice — auto-prime fires only when `.claude/project/intent.md` exists; manual `/craft:prime` is always available. No formal decision artifact needed.

#### Why dropped, not parked

These items had been carry-overs from earlier brainstorms but stopped producing new design tension. Parking them perpetually inflates the open-questions surface; explicitly dropping them keeps the decision space focused.

### D27 — Personality Autoload (3-Tier System)

> Decided 2026-05-20. Closes the parked "Capability / personality autoload" item from `plugin-architecture.md` §13 item 10. Grounded in the developer skill extracted from `research/real_live_projekt/.claude/skills/developer/` — which mixed universal, stack-specific, and project-specific content monolithically.

#### Three tiers

The personality system is split into three portable layers, mapped to natural clusters observed in the existing developer skill:

```
┌──────────────────────────────────────────────────────┐
│  Tier 3 — Project-Overlay                            │
│  Where:  .claude/project/rules.md  (already exists)  │
│  Loaded: by /craft:prime                             │
│  Owns:   project-specific commands, conventions,     │
│          domain rules, tool bindings                 │
├──────────────────────────────────────────────────────┤
│  Tier 2 — Stack-Pack  (monolithic)                   │
│  Where:  plugin:  skills/stack-<lang>-<fw>/SKILL.md  │
│          user:    ~/.claude/craft-personalities/...  │
│  Declared in: rules.md `## Personality` block        │
│  Loaded: by /craft:execute, /craft:test,             │
│          /craft:refactor (explicit Read)             │
│  Frontmatter: `disable-model-invocation: true`       │
│  Owns:   language idioms, framework patterns,        │
│          test-framework idioms, anti-patterns        │
├──────────────────────────────────────────────────────┤
│  Tier 1 — Senior-Dev Baseline                        │
│  Where:  skills/senior-developer/SKILL.md            │
│  Loaded: by /craft:prime, always active              │
│  Frontmatter: `disable-model-invocation: true`       │
│  Owns:   stance, quality hierarchy, workflow gates,  │
│          test-discipline matrix, problem-playbook    │
└──────────────────────────────────────────────────────┘
```

Override precedence (when contents conflict): **Tier 3 > Tier 2 > Tier 1**. The project's `rules.md` always wins. This is consistent with the existing CRAFT rule-conflict resolution (D17): Rules > State, Rules > Intent (override offered).

#### Why monolithic stack-packs (no PHP/Laravel/Filament split)

A stack-pack bundles `<language> + <framework> + <test-framework>` into one named unit (e.g., `stack-php-laravel`). The earlier brainstorm proposal of "PHP general" → "PHP Laravel" → "PHP Laravel Filament" composition was rejected — the population of users per stack is small, and duplication between `stack-php-laravel` and `stack-php-symfony` is fine. Simplicity beats reuse here.

#### Why hybrid distribution

CRAFT ships a curated starter library of stack-packs (beginning with `stack-php-laravel`, extracted from the validated `real_live_projekt/developer.md`). Users can add their own at `~/.claude/craft-personalities/`. Plugin updates refresh shipped packs; user-added packs are untouched. This mirrors the marketplace model: official content + user content, both discoverable, no overwrite.

#### Why declared + explicit-load for Stack-Pack

`rules.md` is the single source of truth for what stack-pack is active in a given project. Implementation-time commands (`/craft:execute`, `/craft:test`, `/craft:refactor`) read this declaration and load the skill explicitly via `Read`. CC's native description-triggered auto-activation is **off** for stack-packs (`disable-model-invocation: true`) to prevent cross-stack contamination (e.g., a Python pack activating in a Laravel project when "Python" is mentioned in passing).

This is consistent with `feedback-human-control`: durable loading is human-controlled, not LLM-opportunistic.

#### Why Senior-Dev is loaded by /craft:prime, not lazy

The Senior-Dev baseline is small (~2-3KB), universal (no stack-specific risk), and relevant in every phase (planning, debugging, executing, recapping). Loading it once at session start, like `skills/workflow/`, matches its semantic role: the embodiment of the CRAFT mindset itself. Stack-packs are large (~8-10KB+), framework-specific, and only relevant during code-near work — those stay lazy.

#### Open implementation details (out of scope for D27)

These belong to the implementation slice when it opens:

- How `/craft:onboard` heuristically detects the stack and proposes a stack-pack name (composer.json → `stack-php-laravel`, package.json with Next.js → `stack-ts-nextjs`, etc.).
- Exact schema of the `## Personality` block in `rules.md` (single field vs. structured section, optional vs. required).
- Behavior of `/craft:prime` when `rules.md` declares a stack-pack that is not installed (warn + fall back to Senior-Dev only).
- Whether `/craft:plan` and `/craft:debug` also load the stack-pack (current assumption: no — Senior-Dev is enough for planning and debug-protocol negotiation).
- Content extraction work: split `research/real_live_projekt/.claude/skills/developer/` into `skills/senior-developer/` (Cluster A) + `skills/stack-php-laravel/` (Cluster B), with Cluster C (project-specific) staying in the existing `rules.md` template.

#### File structure (canonical)

```
skills/
├── senior-developer/
│   └── SKILL.md
└── stack-php-laravel/
    ├── SKILL.md
    └── references/
        ├── code-quality-standards.md
        ├── framework-patterns.md
        └── test-patterns.md
```

User-added packs mirror the same shape at `~/.claude/craft-personalities/stack-<name>/`.

#### Extension (2026-05-20) — Tier-1 singularity & Tier-2 naming convention

> Brainstorm-refined from `brainstorm-personas-wishlist.md`. Two threads resolved;
> one wished item explicitly relocated out of D27 scope. Additive — D27's tier
> model is unchanged; only the Tier-2 name pattern is generalized (see below).

##### Tier 1 stays a single baseline

The wishlist proposed a second Tier-1 personality ("Senior Reviewer") and inferred
"Tier 1 may hold multiple parallel roles." That inference is **rejected**. A reviewer
is the *same* Senior-Developer baseline — same quality hierarchy, same stance, same
architecture understanding — invoked differently. It carries no personality content
the baseline lacks.

The one genuinely review-specific element — severity grading of findings — splits
cleanly and needs no new personality:

- **Judgment** (is a finding architecture-/security-critical or cosmetic?) is senior
  judgment and already lives in the baseline's quality hierarchy.
- **Mechanics** (the explicit severity ladder, the findings format, what the agent
  does per tier) is process — comparable to the autonomy matrix or commit convention.

→ **Tier 1 owns exactly one baseline skill (`skills/senior-developer/`), unchanged.**
The wishlist's "Senior Reviewer" Tier-1 entry is dropped.

##### The reviewer is a workflow construct, not a personality (carry-over)

"Senior Reviewer" stays a wanted capability — the four-eyes principle: a fresh agent
reviews finished, refactored code against existing architecture/project decisions,
flags silent revocation of prior decisions (unless the slice deliberately replaced
them), grades findings by severity, and leaves already-good code better.

Because it is the baseline skill + a fresh agent + a review brief, it belongs to the
*workflow*, not to D27's personality tiers. Provisional placement: a `/craft:review`
step after Phase 7 (Refactor), before Phase 8 (Commit) — Execute → Refactor → Review
→ Fix → (optional Refactor) → Commit. Whether Review becomes a formal new phase or a
step inside the existing model is a separate decision.

→ **Carry-over:** open a dedicated decision for the review step — phase-model
placement, the severity rubric, the fresh-agent invocation. Out of scope for D27.

##### Tier-2 naming convention

D27's file structure shows `skills/stack-<lang>-<fw>/`. This extension generalizes it:

- **Pattern:** `stack-<language>[-<context>]` — the second segment is **optional**.
- The second segment is not strictly "framework" but the **idiom-defining world**:
  usually a framework (`laravel`, `symfony`, `django`), occasionally a domain (e.g.
  data-science). It always denotes the thing that makes this idiom set genuinely
  different from the bare language.
- **Frameworkless packs are first-class, not degenerate.** `stack-bash` (no framework
  concept) and `stack-python` (vanilla) are complete monolithic packs carrying the
  language's native best practices. "Vanilla Python" and "Python + framework" are two
  distinct packs — related, but separate — consistent with D27's no-composition /
  duplication-is-fine rule.
- **The test framework is NOT a name segment.** A pack does not silently bake one
  test tool. Per language (and differently with/without framework) it carries a
  *menu* of standard tooling — test framework, linter, static analysis — each
  annotated with the community-recommended default and its trade-offs.
- The *active* tooling choice is a **Tier-3 decision**: `/craft:onboard` surfaces the
  pack's recommendation, the user chooses, the choice is recorded in `rules.md`.
  Recommendation, not mandate (cf. `feedback-recommendation-over-blocking`).

This sharpens the tier split: **Tier 2 = what the stack knows and recommends;
Tier 3 = what this project chose.**

##### Wishlist disposition

- `stack-php-laravel` — canonical, unchanged.
- `stack-php-symfony` — valid; fits `stack-<language>-<context>`.
- `stack-python` — valid frameworkless pack (vanilla); `stack-python-django` etc. are separate packs.
- `stack-bash` — valid frameworkless pack; bash has no framework concept — fine.
- "Senior Reviewer" — removed from Tier-1 wishlist; relocated to the review-workflow carry-over above.

### D28 — Code Review Phase (Phase 8)

> Decided 2026-05-20. Resolves the review-workflow carry-over parked by D27's
> extension block. The "Senior Reviewer" is a workflow construct, not a personality
> (see D27 §6 extension) — this decision gives it phase rank, an autonomy profile,
> and a findings rubric.

#### Phase placement

Review becomes a standalone **Phase 8**; the former Phase 8 (Commit) shifts to
**Phase 9**. The model is now nine phases:

1 Brainstorm · 2 Align · 3 Plan · 4 Execute · 5 Test · 6 Recap · 7 Refactor ·
**8 Review** · 9 Commit

Review sits *after* Refactor deliberately: it reviews the artifact that will actually
be committed. A CRAFT slice is small by design (D10/D12) and Phase 7 refactoring is
bounded (D22: max 2–3 items), so the post-refactor delta is small — one late review
is enough. No second, earlier review is baked into the model. For an unusually large
slice the agent **may recommend** an extra ad-hoc `/craft:review` earlier (Level-1
autonomy: recommend, human decides) — an opt-in escape hatch, not a phase.

Slash command: `/craft:review`.

Knock-on: `/craft:recap` currently states its draft becomes the slice-archive entry
"in Phase 8" — that archive write moves to Phase 9 (Commit).

#### What Review does

Phase 8 both **finds and fixes** — but fixing is bounded, so the committed artifact
stays trustworthy without a re-review. The review agent produces severity-graded
findings and resolves them per the rubric below.

#### Findings rubric — two axes

Findings are classified on **two orthogonal axes**:

- **Severity** — does this *have* to be resolved before Commit?
  - *Heavy*: architecture violation, security issue, a test that technically passes
    but is task-wise wrong (signals a misunderstanding), silent revocation of a prior
    decision not deliberately replaced by this slice.
  - *Light*: code style, a small missing test case, cosmetics.
- **Fix-nature** — *where* is it resolved?
  - *Local edit*: a paged-in developer could finish it in ~half an hour — one-liner,
    add a missing test case, style. → fixed **in Phase 8**.
  - *Needs rethinking*: something is genuinely wrong and the original developer must
    reconsider it with the reviewer's notes. → **escalated**, never fixed in Phase 8.
    Fix-nature is "edit vs. rethink", not "small vs. large" — a task-wrong test is a
    tiny edit but still escalates, because it is a misunderstanding.

The 2×2:

| | Fix = local edit (in-phase) | Fix = needs rethinking (escalated) |
|---|---|---|
| **Heavy** | Review agent fixes in Phase 8 | Escalated — **blocks Commit**: loop back to Phase 4 / spin off a new slice before this slice may close |
| **Light** | Review agent fixes in Phase 8 | Recorded as a **follow-up**; **Commit proceeds** |

Severity decides whether a finding blocks Commit; fix-nature decides whether it is
resolved here or by escalation.

#### Soft volume cap

On top of the edit-vs-rethink line, a **soft count cap** guards against many tiny
fixes summing to a large unreviewed delta: once in-phase fixes exceed **N** (default
5, configurable in `rules.md` under `## Self-Verification Settings`), the agent stops
and **recommends** escalating the whole batch rather than fixing it. Soft = a
recommendation, not a hard block (cf. `feedback-recommendation-over-blocking`).

#### Fresh-agent invocation

Review runs as a **subagent with a fresh context window** — the four-eyes principle.
Independence comes from the clean window, not from blinding the reviewer.

The review agent is loaded with:

- the Senior-Developer baseline (D27 Tier 1) and the project's Stack-Pack (D27 Tier 2
  — review is code-near work, like Execute/Refactor);
- the slice's task/intent and plan;
- all prior project decisions (to catch silent revocation);
- the final code / diff under review;
- the **Phase 6 Recap** as the developer's "thinking trace" — a *summary* of
  what/why, mirroring a human PR description, not the raw Execute logs;
- this findings rubric.

The Recap is the existing artifact that plays the PR-description role — no new
artifact is introduced.

#### Why

- One late review (post-Refactor) reviews the real shipped artifact; an earlier
  review would be partly invalidated by the refactoring that follows it. Small slices
  + bounded refactoring make a single review sufficient — cost stays proportionate.
- Capped, edit-only in-phase fixes keep the committed delta small enough that
  re-review is genuinely unnecessary; anything bigger escalates.
- Working *with* the Recap (not in full isolation) mirrors real human review: the
  reviewer sees a summary of intent, which makes "what/how/why" fast to reconstruct,
  while the fresh context window still prevents implementer bias.

#### Open implementation details (out of scope for D28)

- Exact escalation mechanics: loop-back to Phase 4 vs. spinning off a new slice — and
  how a Commit-blocking finding is surfaced and tracked.
- The `## Self-Verification Settings` key name and default for the soft cap N.
- Findings/follow-up format and where light "needs-rethinking" follow-ups are
  recorded (slice archive vs. a dedicated follow-up list).
- Whether `/craft:review` is also independently slash-invocable mid-flow (the
  large-slice escape hatch) and how that interacts with phase state.
- The review agent's autonomy profile in the D13/D14 matrix (Phase-8 defaults).

---

### D29 — Concentrated-Control Execution

> Decided 2026-05-26. Inverts the original "constant control" framing of the plugin
> for execution-heavy phases without weakening the human's grip on the hard ones.

The original framing — *universality with constant control* — describes the discipline
correctly but mis-positions where the control actually has to land. In practice the
human's judgment is load-bearing in a small set of phases (Planning, Recap, Review of
escalations, escalated Bugs); the others (Build, automated Test, in-phase Review
fixes, mechanical Recap drafting) are mechanical enough to delegate.

Decision: control is **concentrated at the hard phases**, delegated at the
mechanical ones. The 9-phase loop is unchanged; the autonomy taxonomy (D13/D14) is
unchanged. What changes is the implicit cadence — the agent is allowed to run
several mechanical phases back-to-back without per-phase confirmation, and the
human steps in at the planned checkpoints.

This decision is the prerequisite for parallel-worktree execution (D30): without
concentrated control the orchestrator would be impossible — every slice would need
per-phase human input.

---

### D30 — Parallel Worktree Execution Architecture

> Decided 2026-05-26 during the slice-009 planning session. Operationalizes D29 by
> defining how the 9-phase loop runs across multiple git worktrees simultaneously.

A new orchestrator command (`/craft:execute`, see D31) takes an epic or a single
slice, creates one git worktree per runnable slice, runs Phases 4–7 inside each via
the `slice-builder` subagent, merges slice-branches into an epic-branch as each
slice clears review, and stops at epic-end for human review. The architecture has
the following load-bearing choices:

- **Worktree location** — `../<repo>-worktrees/<slice-id>-<slug>/`, neben dem Repo
  (not inside `.craft/` in the repo). Reason: tools (npm/Docker/IDEs) scan the repo
  and would otherwise mistake sub-checkouts for the main checkout. Path is
  configurable via `## Worktree Settings` in `rules.md`.
- **Lifecycle** — one worktree per slice, alive from start of Phase 4 until Phase 9
  archive cleanup. Created by `/craft:execute`, not by `/craft:plan` (planning
  stays on main; only execution moves into worktrees).
- **Concurrency** — multiple slices run in parallel via subagents. Sub-tasks within
  one slice remain sequential — cross-sub-task merge coordination has the same cost
  as cross-slice merge coordination without comparable parallelism gain.
- **Phase distribution** — Phase 1/2/3 on main; Phase 4–7 in slice-worktree;
  Phase 8 = merge into epic-branch (orchestrator) or into main (`/craft:commit`);
  Phase 9 = worktree + branch cleanup.
- **Merge topology** — slices merge to an `epic-<NNN>-<slug>` branch inside a
  dedicated epic-worktree; the epic-branch merges to main at `/craft:commit` time.
  Reason: enables a "checkout the full epic for review" mode alongside per-slice
  inspection.
- **Merge strategy** — always `--no-ff` merge commits. Reason: preserves slice
  topology in history, makes parallel build structure visible. Squash or rebase
  would erase it.
- **Slice dependencies** — explicit `Depends-On: [slice-NNN, ...]` frontmatter on
  each slice plan. Reason: file-overlap heuristics are unsafe; cycles are detected
  upfront from the explicit graph.
- **Default review-stop** — at epic-end. Per-slice or per-checkpoint stops opt-in
  via `## Review Checkpoints` in the epic plan. Reason: per-slice stops produce
  review fatigue ("klickt ihn nur sinnlos weiter").
- **Handoff signaling** — `.craft/handoff.md` marker file in the slice-worktree.
  Phase commands write it in subagent mode whenever human judgment is required
  (Phase 5 UX feedback, refactor decisions, Heavy + needs-rethinking findings,
  test failures past the autonomy threshold). A SessionStart hook surfaces
  pending markers when a new chat opens.
- **Provisioning** — `/craft:checkout` does only `git worktree`-related navigation
  and prints a stack-pack-specific hint (e.g., `composer install`). Reason: the
  universal layer stays out of stack-specific dependency installation; the
  stack-pack carries that knowledge.
- **Cleanup** — automatic at Phase 9 archive (worktree-remove + branch-delete).
  `/craft:worktree-clean` exists as a safety net for orphans from interrupted
  runs. `/craft:abort` asks before removing an active worktree.

#### Three companion commands

- `/craft:checkout <slice|epic>` — switch into a worktree for human inspection.
- `/craft:worktree-status` — list every active CRAFT worktree.
- `/craft:worktree-clean` — reconcile orphans.

These are described concretely in `commands/{execute,checkout,worktree-status,worktree-clean}.md`.

---

### D31 — `/craft:execute` Rename + Orchestrator-Delegation Pattern

> Decided 2026-05-26 alongside D30. Resolves a naming collision and fixes the
> "two code paths per phase" risk that D30 would otherwise introduce.

The Phase-4 build command was originally named `/craft:execute`. The autonomous
orchestrator introduced by D30 wants the same name — `/craft:execute <epic>` is the
most discoverable framing of "run my plan." Rather than name the orchestrator
something weaker, the Phase-4 command is renamed:

- `/craft:execute` (Phase 4 build) → `/craft:build`. The Phase-4 work is
  semantically "build the slice", and the new name reflects that.
- `/craft:execute` is freed up for the orchestrator from D30.

A one-time migration cost; the wrong name lingers forever.

**Delegation pattern.** The orchestrator does **not** duplicate Phase 4–7 logic.
Inside each slice-worktree, the `slice-builder` subagent invokes the existing
per-phase commands (`/craft:build`, `/craft:test`, `/craft:recap`,
`/craft:refactor`, `/craft:review`) in sequence. Each of those commands now carries
a `## Subagent Mode` section defining what it does when invoked by the slice-builder
rather than directly by a human: write `.craft/handoff.md` and pause (Phase 5,
refactor decisions, Heavy + needs-rethinking findings) or auto-draft
(Phase 6 recap). Reason: one canonical phase implementation, reused across manual
and automated runs — no drift between two code paths.

The workflow skill (`skills/workflow/SKILL.md`) carries the formal subagent-callable
contract and the `.craft/handoff.md` schema.

---

### D32 — Autopilot Mode (Opt-in Inversion of Concentrated Control)

> Decided 2026-09-12 in a design brainstorm. Design record:
> `.claude/project/design/autopilot-mode.md`. Extends D29–D31; deliberately relaxes D21
> ("Phase 5 cannot be skipped") and D28's human routing of escalations — **only** inside an
> explicitly started autopilot run.

Since D29, models have become capable of running a full development cycle unattended. D29
concentrated human control at the hard phases (Planning, Phase-5 exercise, Recap, escalated
Review/Bugs); every autonomous run still halts at each of those touchpoints. Autopilot is an
**opt-in mode** in which the human defines an epic and hands off the rest of the cycle to
agents. The human talks only to the **master agent** (the main session), which steers all
subagents.

Decision: autopilot is a **separate, explicitly started mode**, not a new default. Outside it,
D21/D28/D29 apply unchanged.

- **Human touchpoints in autopilot** — reduced to exactly three: (1) epic definition (Vision +
  rough decomposition), (2) **one plan gate** after the architect review, (3) **epic-end
  sign-off** (digest + batched UX check + merge to `main`). Plus escalations the ping-pong breaker
  or a blocker raises. Planning remains the hard phase in human hands.
- **Stage A — planning** — `slice-planner` agents (fresh context) turn decomposition entries into
  full slice plans (the three universal questions answered from Vision + codebase, `Depends-On`,
  a `Touches:` forecast). One `plan-architect` agent reviews the package from above — overlaps,
  contradicting contracts, order/dependencies, sizing. Max 2 revision rounds, then the plan gate.
- **Stage B — sequential slice loop** — slices run one after another in dependency order:
  budget check → build → agent E2E verification → review ⇄ fix → atomic commits → digest line.
- **Phase-5 replacement** — the agent executes the slice's committed end-to-end Test Strategy
  (agent-browser for UI) and logs the evidence. The human product-feel check is **batched** into
  a demo script at epic end. *Why not per-slice human tests:* it defeats hands-off. *Why not
  agent-only:* product feel is still the one thing agents cannot judge (D21's core insight).
- **Landing** — agents commit atomically on `epic-<NNN>-<slug>` (one `--no-ff` merge per slice);
  `main` stays untouched until the human's epic-end go-ahead. *Why:* a run can be stopped at any
  point without half-finished epics on `main`; approve ≠ merge stays intact.
- **Ping-pong breaker** — review findings carry stable IDs; from round 2 on the reviewer must
  mark each prior finding `resolved | still-open | disputed`. Deterministic trip: a finding
  still-open in two consecutive rounds, rounds > max (default 3), or the same finding disputed
  twice. On trip, the finding becomes a verification protocol **frozen jointly by builder and
  reviewer** (replacing D19's human freeze) and the `/craft:debug` loop runs (max 5 attempts);
  still red → slice `blocked` (`decision`) → master escalates with a compact package. Counters
  live in the slice plan, not in prose — per the slice-031 lesson, prose is not checkable.
  *Built differently (2026-09-30):* slice-052 derives the counters from the findings record and trips on the first
  reopen of a looped-back finding or at the round cap, blocking with a ≤15-line package; slice-053 **drops the debug
  loop after a trip** (review findings are often not command-verifiable, and a trip already means one autonomous
  attempt failed) and runs the jointly frozen protocol + `/craft:debug` loop for Phase 4's 2nd same-symptom fix and
  a failed Phase-5 check instead, each attempt judged by `verify-run.sh` (D35).
- **Human-only decisions survive** — blocker direction calls (spawn/park/descope), `intent.md` /
  `rules.md` mutations (Level 0), push and merge to `main`. Phase-9 promotions default to `[K]`;
  `[I]`/`[R]` candidates are collected for the epic-end sign-off.
- **Master discipline** — the master never writes code and holds only digests; all run state
  lives on disk (epic plan `## Autopilot Log`). A restart costs a prime plus the log, not the
  history.
- **Budget guard** — before each slice the master reads the 5h/7d window usage and a
  self-calibrating per-slice forecast; it does not start a slice that would cross the soft
  threshold, stops at a sub-task boundary on the hard threshold, and stops immediately on the
  overage signal. Thresholds are profile-configurable. Without usable usage data it falls back
  to conservative mode (halt after every slice).
- **Cache guard** — before any turn that ends waiting on the human, the master writes the
  handoff **first** and states the prompt-cache expiry; an answer after expiry is routed to a
  fresh session instead of an expensive cold re-read. *Why pre-emptive:* a waiting session
  cannot run a timer.
- **Engine** — master session + subagents (reusing `slice-builder` / `code-reviewer`, D31's
  delegation pattern); resumable across sessions via handoff. The Workflow tool is evaluated
  in a spike, not adopted as the foundation (its resume is same-session only).
- **Resolution matrix in one place** — phase commands keep their `## Subagent Mode` and keep
  writing `.craft/handoff.md`; the master applies the touchpoint→resolution matrix. The
  per-phase logic is never duplicated.

**Consequence:** `intent.md`'s "human control concentrated at the hard phases" gains an explicit
autopilot exception (via `/craft:intent-update`). Open items (subagent cache TTL, threshold
defaults, statusline refresh during subagent runs, prompt-blocking hook behavior, model-tier
aliases / D2) are resolved in the epic's spike slice.

---

### D33 — CRAFT Repo Pilots Evidence-Based Phase 5 (Outside Autopilot)

> Decided 2026-09-13 during slice-032 Phase 5. Project-scoped Repeal (rule-override stage 3) for
> **this repository only**; recorded in `.claude/project/rules.md` → Workflow Rules. Narrows D21
> (Phase 5 hands-on exercise) and D28 (Phase 8 review) for the plugin's own source repo — an
> exception to D32's "Outside it, D21/D28/D29 apply unchanged."

In the CRAFT repo a hands-on Phase-5 sandbox rarely adds signal: the artifact is readable command
prose plus deterministic, harness-covered scripts, and under B2 a running session exercises the
*installed* plugin, not the change under test — so a mandatory manual exercise gave false comfort.

Decision: Phase 5 here runs on **automated evidence** — harnesses, helper runs, and (where cheap)
headless `claude -p --plugin-dir` probes from a scratch copy — presented as an evidence report the
human answers `[W]/[B]/[U]` on. The human still gives the verdict; the agent never fabricates it.

- **Compensation** — Phase 8 runs in two passes: the standard rubric review, then a fresh-context
  scenario walk-through that executes the changed command prose step by step against concrete edge
  cases. *Why:* the dominant risk here is how an agent interprets prose, which reading alone misses
  (slice-032: the session's own prime missed a drift that both probes caught).
- **Mandatory human test carve-outs** — fail-open hooks, destructive git/worktree paths,
  settings/permission writes, interactive-only behavior, and any surprising probe result.
- **Scope** — this repo only. Consumer projects keep D21 unchanged; `/craft:test` and
  `skills/workflow/SKILL.md` ("Phase 5 cannot be skipped") are deliberately **not** edited — the
  general mechanism for an evidence-based Phase 5 belongs to the autopilot epic (F6, D32), for which
  this repo is the pilot. Until then the project rule and the command prose disagree on purpose;
  the rule, not the prose, governs this repo.

### D34 — CRAFT Never Goes Around a Permission Rule; State Over Deletion

> Decided 2026-09-30 while planning slice-050 (roadmap B19). Cross-cutting: binds every CRAFT
> command and helper that removes a file, and the `/craft:execute` lock.

slice-049's human test ran under a user setting that denies `Bash(rm:*)`: every slice close stopped
the autopilot run, and the execute lock was never released. The rule is set on purpose, and a
project or local `allow` cannot lift a deny set at another level (code.claude.com/docs/en/permissions,
verified 2026-09-29).

Decision:

- **CRAFT never goes around a user permission rule.** When the effective settings deny or ask on
  removing a single file, CRAFT moves closed files into a gitignored, read-blocked
  `.claude/plans/.closed/` instead — automatically, reported by `/craft:prime`. *Why ask too:* an
  ask rule prompts at every plan close, which stalls an autopilot run like a deny.
- **A helper never deletes a project file.** Without a rule it returns the delete command and the
  agent issues it, so Claude Code's permission check stays the final judge. *Why:* a script that
  deletes passes around the rule whenever detection misses one; the split turns a detection gap
  into a prompt or a stop, never a forbidden deletion. Exempt: a script's own temp files; a
  **tracked** file, which git can restore (`plan-landing.sh` removes tracked plans before its commit,
  and one the synced trunk still tracks); and CRAFT's per-session marker `.claude/plans/.primed`,
  removed by the SessionStart hook — hook commands run outside the permission check, so no user rule
  is gone around.
- **State lives in content, not in a file's existence.** The lock is never deleted; it carries
  `held` / `released`, and a takeover follows a fixed rule, never the agent's judgment. Applies
  slice-036's derived state over cleanup; settles slice-049 T1-a.
- **Cleanup is the human's.** `.closed/` over a threshold yields a copy-ready delete command at
  session start; CRAFT never deletes it.
- **Scope** — tiering the user's own settings (recursive removal denied, single-file on ask) is the
  user's work, not CRAFT's.

### D35 — Autopilot Verifies by Command, Not by Report; the User's Rules Govern the Checks

> Decided 2026-09-30 while planning slice-051 (epic-003 entry `autonomous-verification`, design
> record Q2). Scope: Phase 5 inside an autopilot run only; outside it, D21 / D33 apply unchanged.
> Extended by D44 (2026-12-17): for a slice with a UI, Phase 5 adds a browser check to the checks by command.

Q2 replaced the autopilot's Phase-5 stop with an agent-run end-to-end check. slice-045 and slice-049
showed that an agent's report is no evidence — a worker misreported its wait, probed masters reported
complete runs that the files contradicted — and `rules.md` already makes files, not reports, decide a
probe verdict.

Decision:

- **A helper runs the checks and writes the evidence.** A slice's `## Test Strategy` carries a
  machine-readable `<!-- craft:verify -->` block; `scripts/verify-run.sh` executes it and appends the
  evidence round to the plan itself. The builder never judges its own verification. *Why not* the
  builder running the prose Test Strategy: the verdict would be its own report.
- **Only a clean pass replaces the stop.** A failing check, a missing block or a refused one is
  today's Phase-5 stop (`awaiting-test`, the run stops), with the evidence named for the human's
  `[W]/[B]/[U]`. A debug loop before the stop belongs to the ping-pong breaker.
- **The user's rules govern the checks too.** A command run inside `bash verify-run.sh` never reaches
  Claude Code's permission check, so every check command is matched against the deny / ask rules of
  every settings level a script can read — the matcher D34's `delete-mode.sh` uses, one shared
  definition — before any check runs; a match or doubt refuses the whole block. The matcher splits and
  unwraps a command the way Claude Code does (subcommands, substitutions, wrappers, assignments) and
  goes further where that only adds refusals (a program's basename, `env` / `sudo`, the string of
  `bash -c`). *Unlike D34 there is no backstop:* a form the matcher does not see simply runs. Known
  limits: commands inside a script or file a check calls, `eval`, aliases and functions, interpreters
  other than the shells (`python -c`, `perl -e`). The checks are the plan's committed Test Strategy,
  written before the code and read by the human at planning.
- **The human keeps the product feel.** Each slice's demo block is collected into the epic plan's
  `## UX Demo Script`, walked by the human at the epic-end sign-off.

### D36 — CRAFT May Wire the Statusline Tap, Only on a Yes and Reversibly

> Decided 2026-10-06 while planning slice-059 (roadmap F9, a slice-058 follow-up). Amends slice-058's
> decision "CRAFT never writes the user's `statusLine` setting".

The budget guard (slice-058) reads the plan's usage windows only from the statusline JSON, through the
tap `scripts/statusline-tap.sh` that must sit in the user's `statusLine` command. A plugin cannot put it
there: a plugin's `settings.json` carries only `agent` and `subagentStatusLine`, and Claude Code runs no
plugin install or update hook (plugin reference, read 2026-10-06). Left to a README recipe, the guard
runs blind — conservative mode, a stop after every slice — for every user who never wires it.

Decision:

- **A helper may write the user's `statusLine` — only after a yes.** `scripts/ensure-statusline-tap.sh`
  reports the wiring (`--check`), and `/craft:prime` / `/craft:onboard` offer `--apply` at Level 1 with
  the diff shown first. *Why not* keep "never writes": the guard's protection would depend on a manual
  step most users skip, and the compound-command quoting the recipe asks for is easy to get wrong.
- **Every write is reversible.** `--apply` and `--remove` back the file up first; `--remove` restores the
  user's own command. A wrapper CRAFT can put in it must also be able to take out.
- **Never wire to a path that does not exist.** The target is the marketplace clone's tap, its location
  read from `known_marketplaces.json`; while that clone is older than the release that ships the tap, the
  helper refuses — `sh` on a missing file would break the user's statusline.
- **The user level only.** A project or local `statusLine` wins over the user's; the helper names it and
  writes nothing there — wiring the user level under it would change nothing visible.

### D37 — Closing an Autopilot Epic Is a `/craft:commit` Mode, Not Part of the Run

> Decided 2026-10-06 while planning slice-061 (roadmap B24). epic-003, the first epic an autopilot run
> finished, had to be archived and closed by hand.

After a5's `[Y]` no CRAFT command wrote the epic archive or closed the epic plan: `/craft:commit` closes an
epic only in Epic-finalize mode, which it detects by an epic worktree an autopilot run never creates, and
`commands/execute.md` said closing is not part of the run.

Decision:

- **The close is a mode of `/craft:commit`, run on the trunk after the merge.** *Why not* a5 after `[Y]`:
  under `pull-request` the merge happens on GitHub after a5, so a5 cannot close in every case; and a
  commit mode reuses Epic-finalize's decisions walk, epic archive and plan closing by delegation instead of
  describing them a second time. a5's `[Y]` hands over with `Recommended next: /craft:commit`.
- **Closability is derived, never stored.** One helper, `scripts/epic-close-state.sh`, decides from git and
  the epic plan whether the epic is merged into the trunk and every decomposition entry has landed. "Is an
  ancestor" alone is no proof of a merge — a branch without own commits is an ancestor of every trunk.
- **The walk covers the epic's own decisions only.** The slices' decisions were recorded `[K]` by the run
  and stay in their archives; promoting one stays open to the human by hand.
- **The merged epic branch is deleted with `git branch -d`,** as Epic-finalize does — `-d` refuses a branch
  that is not merged.
- **`direct` only, for now.** Under `pull-request` + `Protected-main: yes` the archive commit may not land on
  the trunk directly; that path needs Epic-finalize's two passes and stops with a clear line until a
  roadmap entry builds it.

### D38 — Every Finished Epic Closes Through `/craft:commit`, Its Archive From One Template

> Decided 2026-10-06 while planning slice-062 (roadmap B26). Amends D37: the mode is renamed Epic-close and widened.

Two gaps, one cause. The epic archive was defined in one sentence of `/craft:commit` Step 5 and had no template, so
each run invented its layout (slice-061: one archive without `## Commits`, the next with its commits twice). And a
sequential epic (`/craft:execute` s5) had no close path at all — s5 reports "Epic complete" and releases the lock;
epic-001 and epic-002 were archived by hand, like epic-003 before D37.

Decision:

- **One template.** `templates/epic-archive.md.template` is the one definition of an epic archive; Epic-finalize and
  Epic-close write from it, and their post-assertion checks the archive against the template's own headings — no
  copy of the list. The commits appear once, in the frontmatter (`> Merge:`); the per-slice commits stay in the slice
  archives, and so do their follow-ups — the epic archive points to them instead of copying them.
- **Every finished epic closes through Epic-close.** D37's Autopilot-epic-close becomes Epic-close, for an autopilot
  epic (merged on a5's `[Y]`) and for an epic without an autopilot log: closable when every entry landed and no
  unmerged epic branch exists — a sequential run, or an epic worked slice by slice by hand. s5 hands over with
  `Recommended next: /craft:commit`, as a5 does.
- **The close is asked for.** Without a5's `[Y]` there is no explicit human signal, and "every entry landed" can be
  true of an epic the human still means to extend; the mode asks `Close <epic> now?` before it writes anything.

### D39 — Epic-close Runs on the PR Path in Two Passes, on the Epic's Open PR or Its Own Close PR

> Decided 2026-10-07 while planning slice-068 (roadmap B25). Amends D37's "`direct` only, for now" and its first bullet (Epic-close runs on the trunk after the merge — on the PR path the record rides on the open PR, before the merge), and D38's E3 stop.

Under `Merge → Type: pull-request` + `Protected-main: yes` the epic archive, the promotions and the epic plan's removal
cannot be committed on the trunk, so Epic-close stopped at `STATE=pr-path` / E3 and said "close it by hand".

Decision:

- **Two passes, keyed off the epic plan's `Status:`** — the shape Epic-finalize already has. The first pass runs the
  decisions walk, writes the epic archive and commits both, then `plan-landing.sh close --keep-copy`, pushes, and sets
  the epic plan to `Status: awaiting-approval` with `> PR: #N <url>`; nothing lands on the trunk. The second pass, after
  the GitHub approval, is Step 6's second invocation (`gh pr merge --merge`, never `--admin`), then
  `plan-landing.sh sync`, then `git branch -d` and Step 7b. No new merge or sync logic.
- **The close rides on the open PR when there is one.** An autopilot epic whose a5 `[Y]` opened PR #N and whose PR is
  still open takes the record on its epic branch, so it reaches the trunk with the one approved merge. Every other epic
  (a sequential one; an autopilot one whose PR was merged first) has no open PR to ride on: the first pass cuts
  `<epic-id>-<slug>-close` from the synced trunk and opens its own close PR. *Why not* only the epic branch: a
  sequential epic has none, and an autopilot epic merged before the close would otherwise be unclosable under protected
  main.
- **The helper reads it, git proves it.** `epic-close-state.sh` reads an epic plan at `Status: awaiting-approval` as
  `STATE=closing` (its close PR is open, nothing else may close it), and a `PR #<N> opened` epic whose branch is merged
  into the synced trunk as `closable`, by the same merge-commit rule as a direct merge. A squash or rebase merge leaves
  no such commit and stays `pr-path` — a known limit.
- **The close is meant to run before the approval.** A push after an approval adds commits the human has not approved,
  and GitHub may dismiss it. a5's PR hand-over says to run `/craft:commit` first and approve afterwards.

### D40 — Every Human Choice Is Asked as a Click

> Decided 2026-10-08 while planning slice-072 (epic-005, entry `clickable-choices`). Amends the lettered-choice-prompt
> convention (`skills/workflow/SKILL.md`) and `/craft:abort`'s typed-ID confirmation.

CRAFT asked for decisions in a mix of typed letters (`[W]/[B]/[U]`, `[K]/[I]/[R]/[D]`, `[Y]/[N]`), typed yes/no and free
text. Every switch between "click" and "type" is friction at points where the answer is a choice.

Decision:

- **In an interactive session, every choice is an `AskUserQuestion` click.** A lettered menu becomes one question whose
  options are the menu's letters (label: letter + meaning; description: the consequence). A yes/no confirmation
  ("Proceed?", "Is that right?") is a two-option question. The legend in the command prose stays the one source of the
  options; the convention renders it. (Amended, slice-076: the site itself also names the tool — see below.)
- **Open questions with typical answers offer them.** Where the answer is free text but has likely values (a trigger
  category, a language, a slice name derived from the context), the agent offers context-derived suggestions as options;
  "Other" stays for the user's own text. Questions with no meaningful presets (a Vision, a bug description) stay typed.
- **The tool's limits shape the menu, not the decision.** A question takes 2–4 options plus the automatic "Other", up to
  four questions per call: a larger menu is split into steps or grouped; an option that needs a parameter (`[R] <ids> —
  <note>`, `[O] Other language`) asks for it in a follow-up.
- **`/craft:abort` confirms with two clicks instead of a typed ID** (human choice) — the second question names the
  slice-ID and that the step cannot be undone. *Cost:* less friction than typing the ID; accepted.
- **Where no human can click, nothing changes.** `AskUserQuestion` is removed from subagents and unavailable in headless
  `claude -p` (Claude Code docs, verified 2026-10-08): Subagent Mode keeps writing handoffs, and a headless session falls
  back to the rendered legend. *Consequence:* the click itself cannot be shown by a headless probe — the slice's Phase 5
  needs a real interactive test.
- **Exception — the stops that arm the cache guard stay text** (amendment, slice-072 review round 1). The autopilot's
  orphan question, plan gate, a5 sign-off and any question a run stops to ask end the turn so that the human's answer arrives as a *prompt*: the
  `UserPromptSubmit` hook (slice-060 / 070) blocks a prompt that comes after the prompt cache expired, and a click is a
  tool result no hook sees. Those questions render their full legend as text and are typed; every other question of an
  interactive session that is not asked at such a stop is a click. *Cost:* the questions at an autopilot epic's human stops stay typed; accepted — the alternative
  re-writes a whole expired context at the full input price on the click, which is what the guard exists to prevent.
- **Amendment (slice-076, human test T2, 2026-10-08): each site names `AskUserQuestion` itself.** T2 showed zero
  `AskUserQuestion` calls in a full phase loop: the sites only pointed at the convention, and no session ever read the
  target (0 reads of `skills/workflow/SKILL.md`); even "ask as a click" without the tool's name did not bind. So every
  human-choice site in `commands/*.md` and `skills/debug/SKILL.md` carries one sentence on a line marked
  `<!-- craft:choice -->` that names `AskUserQuestion` together with the no-click fallback. This replaces "no command
  carries a second copy" for that one sentence: it is the case where a pointer's handler cannot live behind the pointer
  (rules.md → Code Conventions), so it is stated at each reader and **bound** — `scripts/test-choice-prompts.sh` checks
  the marker, the tool name on the same line and a declared site count per file, both directions. The rule's body (the
  limits, splitting, follow-ups, the no-click fallback, the cache-guard exception) lives in *Choice prompts*; a site sentence may add its own option list but restates no rule. The
  cache-guard stops stay typed, each behind `<!-- craft:choice typed -->` in the block of its arm marker. *Cost:* one
  marked sentence per site; accepted — the alternative, a pointer, is what failed.
- **Amendment (slice-077, human re-test T4, 2026-10-08): dependent questions are asked in a call of their own.** T4 showed
  `/craft:abort` carrying its recency warning and both Step-5 confirmations in one `AskUserQuestion` call: the later
  questions were answered before the first one could end the abort. So a question that depends on an earlier answer
  (or whose point is lost if the earlier one is No) is asked in an `AskUserQuestion` call of its own, the next only
  after the answer; only independent questions share a call. `/craft:abort` called without an argument offers the
  active slices as a click; the click is explicit, so it is not a default (the command's "no defaulting" rule stays).
  The sequence sites carry `<!-- craft:choice sequence -->` and a fixed phrase, bound by `scripts/test-choice-prompts.sh`
  like the tool name; the binding holds the text, not the agent's behavior.

### D41 — The Review Fix Cap Is a Guide Value, With a Hard Ceiling at Twice It

> Decided 2026-10-08 while planning slice-073 (epic-005, entry `soft-fix-cap`). Amends D28's soft volume cap
> (`/craft:review` Step 4, `skills/workflow/SKILL.md` Phase 8).

The in-phase fix cap (`Review in-phase fix cap`, default 5) was soft only interactively: the agent stopped and
recommended a loop-back, and the human waived it again and again for rounds of seven to nine small fixes. In Subagent
Mode — and so in every autopilot run — nobody can waive it: the rest was recorded `open — fix cap, awaiting decision` and
the run stopped for the human.

Decision:

- **The cap is a guide value.** Once in-phase fixes reach it with local-edit findings still open, the agent judges each
  remaining finding against fixed *small-fix* criteria — one file, about 20 changed lines at most, no new behavior and no
  change to an interface, contract or test expectation, the project's tests green after it — and keeps fixing the small
  ones. The same rule holds interactively, in Subagent Mode and in an autopilot run (human choice: "continue and
  report", not "ask by click").
- **A hard ceiling at twice the guide value.** No round applies more than `2 × cap` in-phase fixes; beyond it, and for
  any finding that is not small, the existing route applies unchanged (interactive recommendation to loop back; in
  Subagent Mode `open — fix cap, awaiting decision`). *Why a ceiling:* the cap exists because many small fixes sum to a
  large unreviewed delta — the ceiling keeps that bound while covering the observed seven-to-nine cases.
- **Every fix over the guide value says why it is small.** Its finding line resolves `fixed in-phase: over the guide
  value — <why small>` and the round carries `- note · fix cap (<N>) exceeded: <k> small fix(es)`; the bundle text
  reports the overrun. The findings parser already skips `- note` lines and reads a resolution's note, so the record
  format needs no new resolution value.

### D42 — Auto Slice Flow Is the Default; a Typed "pause" Stops It Cleanly

> Decided 2026-10-08 while planning slice-074 / slice-075 (epic-005, entries `slice-auto-flow`, `pause-watch`). Amends
> D29's per-phase human trigger for interactive slices; autopilot (D32) and `/craft:execute` are untouched.

Outside `/craft:execute`, a slice moved only when the human typed the next phase command — although every phase already
ends by naming it (`Recommended next:`), and the human decisions inside the phases are what actually need the human.

Decision:

- **A profile setting, `## Slice Flow` → `Mode: auto | manual`, default `auto`** — `manual` is today's behavior. The
  `careful` preset ships `manual`, `balanced` and `autonomous` ship `auto`; `/craft:onboard` asks it in the guided
  dialog; `/craft:prime` validates and reports it.
- **One helper decides the next step.** At the end of a phase command, auto flow asks `scripts/flow-state.sh` (mode,
  plan status, later the pause request) and acts only on its verdict: `NEXT=/craft:<phase>` → the agent starts that
  phase itself; `STOP=<reason>` → it stops and says why. Doubt means stop: a wrong automatic step costs more than a halt.
  The status → command map is bound to the declared phase graph by the status-graph harness, never a free copy.
- **Human decisions stay human — as clicks (D40).** Phase 5's W/B/U, review escalations, the decisions walk and commit
  confirmations are asked; the flow continues right after the answer. The flow ends after `/craft:commit`. After
  `/craft:plan` it asks "build now / later" instead of starting the build, so several slices can still be planned ahead.
- **No Stop hook** (human choice) — the helper plus the rule carry the flow; a hook that blocks stopping could fight a
  legitimate stop (an error, a free-text question). Can be added later on evidence.
- **Pause by one word** (slice-075) — a whole message `pause`, `pausieren` or `/craft:pause` (case-insensitive) during
  auto flow is a pause request: a `UserPromptSubmit` hook records it in a marker that is kept as state, never deleted
  (the cache guard's pattern, D34), and the agent records it through the same helper when it sees the queued message
  itself. `flow-state.sh` answers `STOP=pause-requested` at the next boundary (sub-task or phase end); the agent finishes
  the running step, writes the handoff and pauses the slice the normal way. `stop` / `halt` are deliberately not pause
  words. *Why both hook and agent:* whether `UserPromptSubmit` fires for a message queued mid-turn is undocumented
  (2026-10-08) — slice-075's human test decides; the agent path works either way.
- **Amendment (slice-077, human re-test T3 / T5, 2026-10-08, decision `[G]`): a pause word works in auto and manual flow
  alike.** The finding replaces "undocumented": `UserPromptSubmit` did not fire for a message delivered mid-turn (T3), so
  the hook covers only a pause word sent as a prompt of its own; for a word delivered mid-turn the agent's own `request`
  is the path. A pause word makes the agent do four things: record the request first, finish the running step, write the
  handoff (`/craft:handoff`), pause the slice (`/craft:pause`). That sentence is stated at each phase command, marked
  `<!-- craft:pause-word -->` and bound (the reasoning of D40's slice-076 amendment: a pointer the agent never read cannot
  carry it). At every countdown of a slice in flight, `/craft:debug`'s attempt countdown included, a message that is only
  a pause word is the slice's pause request; any other input halts only the countdown or the loop. `/craft:pause` stays a
  pause word (human decision at the plan gate): queued mid-turn it is a command that Claude Code holds until the turn
  ends, so it takes effect only then. When it pauses a slice in flight it writes the handoff first, as the pause action
  does; sent as a prompt of its own it is itself the pause action's run (one handoff, the note composed without asking,
  like `pause`). Every exit of `/craft:pause` that pauses nothing settles a pending request.
- *Cost:* existing projects without the key switch to auto flow on upgrade — the CHANGELOG carries an upgrade note.

### D43 — A Stack-Pack Is Held to One Checked Contract, With Dated Sources

> Decided 2026-11-09 while planning slice-083 (epic-006, entry `pack-contract`). Extends D27's Tier 2; the tiers, the
> monolithic packs and the declared, explicit load are unchanged.

D27 shipped one stack-pack and left its shape implicit: `stack-php-laravel` is the only example, nothing says which
sections a pack must carry, and nothing records how current its content is. Epic-006 adds eight packs built from
research, so a pack's shape and its age have to be stated — and, by this repo's own rule (prose is not checkable,
slice-031), checked.

Decision:

- **The contract is defined once, in the header of `scripts/test-stack-packs.sh`,** and the harness checks every
  `skills/stack-*/` against it: frontmatter (`name` equals the directory, a description, `disable-model-invocation:
  true`), the required `SKILL.md` sections, the reference files listed under `## Reference Files` and present in
  `references/` in both directions, a size budget, and `## Sources`.
- **The shipped template `templates/stack-pack/` is a bound copy, not a second definition.** It exists so a human — and a
  user writing their own pack under `~/.claude/craft-personalities/` — sees the shape; the harness checks the template
  against the same contract, so it cannot drift from it.
- **Every pack says what it rests on and when.** `## Sources` opens with `> As of: <ISO date> · Basis: research |
  extraction`. A `research` pack backs each source line with an `https://` URL; an `extraction` pack names where it was
  extracted from. *Why:* training knowledge is never ground truth (the user's global rule), and a pack's claims about
  versions and tools age — a reader must be able to tell how old they are. `stack-php-laravel` is retrofitted as
  `extraction`, its content unchanged, so no pack needs an exception.
- **The `/craft:onboard` detection table is written whole, in precedence order,** not row by row as packs land: a more
  specific signal (Shopware 6, API Platform, Laravel) must be checked before the framework it builds on (Symfony), and
  that before plain PHP. The harness asserts the declared precedence pairs and that every shipped pack has a row. Names of
  packs not yet shipped stay allowed in the table (`/craft:prime` warns when a declared pack is missing).
- **A pack never migrates a project's toolchain as a side effect** (amended 2026-11-09 while planning slice-092, entry
  `pack-existing-projects`). The rule is stated once, in the Senior-Developer baseline (Tier 1), on a line marked
  `<!-- craft:existing-toolchain -->`: a project's existing toolchain wins over a pack's default, and migrating it is the
  human's decision. Every pack carries a required `## Existing Projects` section directly after `## Stack`, with at least
  one `- ` entry: how to recognise the older or alternative tools of its stack (pip / venv instead of uv, pnpm instead of
  npm, PHPUnit instead of Pest …) and their equivalent commands. The harness checks the section's presence, position and
  non-emptiness and binds the baseline's marked line; the section's content stays a review matter. *Why the rule in the
  baseline, not in each pack:* nine copies of one sentence are the duplication the tabu forbids; a pack holds only what
  is stack-specific. *Why:* `/craft:onboard` proposes `stack-python` for a plain `requirements.txt` too, and a pack that
  teaches only its modern default would lead the agent to `uv add` where `pip install` is right.
- *Not decided here:* composing packs from each other (D27 stays monolithic) and re-verifying `stack-php-laravel`'s
  content.

### D44 — No UI Reaches the Human Unchecked: a Browser Check per Slice and per Epic, Locked Before a5

> Decided 2026-12-17 in slice-112 (epic-009, entry `visual-check-design`), one question per item with the user.
> Extends D35: Phase 5 in an autopilot run is the checks by command **and**, for a slice with a UI, a browser check;
> D35's verification by command is unchanged. Also extends D21's 5a: in an interactive run `/craft:test` 5a runs the
> same check for a slice with a UI before the human gets the demo. Absorbs roadmap F10. Background, causes and the tool research:
> `.claude/project/design/visual-check.md`; this entry's answers stand there under `## Decided`, each with the epic
> entry that builds it.

Twice an autopilot presented an epic as done while its UI had visible defects (easyBeleg epic-003, epic-010): every
check by command was green, the review clean, because D35 tests function, not what the page shows — and nobody between
the builder and a5 looked at the running UI. A memory rule of the agent did not prevent the repeat, and after a
compaction a5's flow text won over it. So the check has to be a step of the flow, and a5 has to be unreachable without
its evidence.

Decision:

- **A check of its own, by an agent of its own.** A new agent (working name `ui-checker`, model opus) with a fresh
  context drives `agent-browser` through Bash, sees its screenshots through Read, and classifies only — it never fixes.
  The builder does not sign off its own work. *Why opus:* the judgment — readable, aligned, no raw or English values in
  a localised UI, "would an experienced developer show this to a client?" — is the code-reviewer's kind of judgment; the
  cost is bounded because the measurable part (horizontal overflow per width) is a helper's, not the agent's.
- **When.** In an autopilot run per slice after the checks by command and before Phase 8, and once across the epic on
  the epic branch before a5. In an interactive run `/craft:test` 5a runs the same check before the human gets the demo
  (F10: "interactive or autopilot"). One helper and one agent for all three.
- **Which slices.** The stack-pack declares its UI paths (views, CSS, components), matched against the slice's diff; a
  plan field names the pages to check and overrides the match; without a pack only the plan field counts; in doubt the
  slice has a UI. A slice without a UI keeps D35 alone; a backend-only project's API / end-to-end tests take the browser
  check's place.
- **Evidence.** A helper writes `## Visual Evidence` into the slice plan — pages × widths (768 / 1024 / 1280 / 1920) ×
  modes (light / dark where both exist), the measured overflow, the findings, the screenshot paths. Screenshots live in
  `.craft/visual/<id>/`, gitignored, never committed. The a5 digest shows one line per slice and one for the epic check.
  A visible layout defect is at least a Light finding, an unusable page a Heavy one (F10).
- **The lock before a5 is mechanical.** A helper, in the pattern of `plan-gate-state.sh`, derives from the evidence
  whether a5 may run: a passed epic check newer than the epic branch's last commit, and no slice with a UI without its
  passed check. A slice with a UI does not land without a passed check.
- **Loop cap 3.** Check → finding → the builder fixes → check again, at most three rounds, then a stop with every
  round's evidence; a finding that comes back after it was fixed stops earlier, like the ping-pong breaker (slice-052).
  Overridable per project.
- **Login: the project's seed account, otherwise a session agent-browser keeps outside the project.** A test account in
  the project's seed (local, public in the repo) is used as it stands. Otherwise the human logs in once in a headed
  browser started with `agent-browser --restore <project key>`; agent-browser saves cookies and localStorage in its own
  state directory under the home directory, and the check restores them through the same key (`--restore-check-url` /
  `-text` tell whether the session still holds). CRAFT names a key, never a file, so the check's own call needs no
  guard exception and F11's rules stay as they are. CRAFT recommends `AGENT_BROWSER_ENCRYPTION_KEY` (AES-256-GCM at
  rest); without it the saved session lies unencrypted in the home directory, readable by Read. Encryption protects the
  file at rest, not against the agent: the checker drives the restored session and could print its token through
  agent-browser's `cookies` / `storage` / `eval`, and the key through an environment dump. CRAFT names this residual
  risk to the human — not a stop; how the checker keeps the session out of its context is handed on below. The agent never reads or types a real password; F14's dev file is not used for this login. An expired session
  (agent-browser drops states after 30 days by default) is a stop. *Why:* F10's "login stays the human's" holds for
  every real credential, and a seed account is no secret. *Why not a `--state` file in `.craft/`* (the first answer,
  revised after review R1-1): registered as a secret file, the guard denies every Bash call that names it, the check's
  own included; unregistered, it leaves the session open to Read inside the project. *Verify when building:* the exact
  state directory and the encryption behaviour on the version CRAFT pins (`slice-visual-check`).
  *Amended by slice-115 (`ui-checker-login`, user, 2026-12-19):* the seed account's automatic form login is split off
  into epic-009 entry `seed-login`; until it lands, a seed account's session is saved once like any other. The
  `- login ::` line requires a logged-in marker (`check-text "<text>"` or `check-url <glob>`, no `check-fn`), and only
  agent-browser's `restoreStatus` `loaded` goes on — a failed marker check is exit 0 with the page opened anyway
  (probed on 0.41.0); anything else is `cannot-run` with the command to save the session again. The human saves it with
  `scripts/visual-login.sh save`, which launches with `--restore-save never` and saves once, at a close naming the key,
  after it saw the marker — `always` at launch autosaves a logged-out state over the session while the human logs in.
  Verified state directories: `~/.agent-browser/sessions/` and `~/.agent-browser/namespaces/<ns>/state/sessions/`.
  *Amended by slice-121 (`seed-login`, user, 2026-12-27):* `- login :: form …` types the seed account into the page's
  form at the start of every browser session (measure, `ui-checker`, demo) through one helper,
  `scripts/visual-form-login.sh`; nothing is saved, nothing expires. "Public and local" is checked, not trusted: the
  named seed file is tracked by git and no secret file, holds user and password word for word, and the login host is
  local, after a redirect too — doubt types nothing. A failed login is `cannot-run`, never a pass and no finding. Known
  limits: a password the seed holds only as a hash is refused; the seed is read in the working tree, so a local
  uncommitted edit counts as public; where the form posts to is not judged. The pages must be on the login's host and a
  marker text must show on the first page too (review R1-1). Probed on 0.41.0: a changed `--action-policy` restarts
  the browser and loses the login, so a session keeps one policy (`measure-form` for the measure).
- **Test data is asked for when the human is there.** The planner names per demo step the data it needs; missing data
  is asked at the plan gate (in an interactive run by `/craft:plan`): generate it or not, which variations — business
  cases that hang together, never meaningless mutations. Generated data goes into the project's seed, where the
  stack-pack says. A step the check still cannot reach is a finding, never a pass.
- **A design reference is compared in words.** When the plan or rules.md names one, the checking agent puts screenshot
  and reference side by side and states the deviation: "matches in principle", or a finding. No pixel diff, no
  configured tolerance (out of scope per the epic's Vision).
- **A check that cannot run stops.** No browser, a server that does not start, an expired session: in an autopilot run
  a ⛔ stop with the reason and the exact command to go on — the slice does not land, a5 stays locked; in an interactive
  run the human gets the reason and decides. Never a silent skip, never a marked line instead.
- **The hand-over.** Only after every check passed does the human get a compact acceptance brief and the choice: a demo
  (`agent-browser --headed --input-mode smooth`, one chat line per step — "now: …, expected: …" — and a recording kept as
  `.craft/visual/<epic>/demo.webm`) or a scenario list to click through; then the merge question. `agent-browser` is the
  one required browser tool; Claude in Chrome is used for the demo only when connected and wanted.
  *Amended by slice-119 (`acceptance-demo`, user, 2026-12-25):* a third answer skips straight to the merge question and is
  logged — CRAFT cannot check whether the human clicked, so a visible skip beats a claimed click. The same choice in
  `/craft:test` 5a and the demo in Claude in Chrome are epic-009 entries of their own (`demo-in-test`, `demo-in-chrome`).
  *Amended by slice-122 (`demo-in-test`, user, 2026-12-27):* an interactive `/craft:test` 5a offers demo or click yourself
  for a slice with pages; after a demo the server runs again so the human can still click, until *How was it?* is answered.
  *Amended by slice-123 (`demo-in-chrome`, user, 2026-12-31):* at both choices the demo can also run in the human's own
  Chrome, offered only while Claude in Chrome is connected. Not recorded (it exports a GIF of its newest 50 frames as a
  browser download, and may show account data); the human logs in themselves (autofill doubled a typed e-mail before); tab
  and server stay open to click on. That the agent opens only the plan's hosts there is a rule in text: no allowlist script
  stands before MCP tools.
  *Amended by slice-120 (`stack-pack-ui-hooks`, user, 2026-12-27):* the match of *Which slices* is a lock. Each pack
  declares its UI paths, asset build, seed location and layout-test tool in `references/ui.md`; a slice whose diff touches
  a UI path without naming a page does not land in an autopilot run, and `/craft:test` 5a shows the files and asks. Only
  the human releases a change nobody can see, before the build (the plan's `- no visible change ::` line, logged at run
  start) — *why not* the builder: it would argue its own check away. Without a pack, or with a user's pack that declares
  nothing, only the plan counts; doubt holds. Layout tests are recommended, never installed.
- *Not decided here:* the agent's final name and its prompt, the helpers' names and formats, the stack-pack field's
  syntax and the plan field's — the building slices settle them within these lines. Also handed on:
  - whether a check with Light findings only counts as passed for landing, and whether visual findings are recorded
    in `## Review Findings` (F10 calls them review findings) — `slice-visual-check`;
  - where the evidence's result lives once a slice has landed (its plan is gone at a5; the slice archive is the likely
    home), which the lock and the a5 digest read — `epic-visual-check-gate`;
  - how epic-check findings are routed (a correction slice or a loop back, the design record's flow step 2) and
    whether the loop cap of 3 also binds the epic check — `epic-visual-check-gate`;
  - keeping the restored session out of the agent's context: the checker runs no `cookies` / `storage` / `state save`
    command (agent-browser's `--action-policy` can gate them), `~/.agent-browser/sessions/` may be registered as a `~/`
    secret pattern under F11's existing grammar, and the check's `--restore-save` policy must not let a check that logs
    out save a logged-out state over the human's session — `slice-visual-check`; *answered by slice-115:* every CRAFT
    call carries a deny-default action policy of agent-browser's action names (0.41.0 ignores the docs' categories),
    both state directories are default secret patterns, every check call restores with `--restore-save never`, and
    the secrets guard denies a direct agent-browser call that loads a session or drives a `craft-` one;
  - which checkout holds `.craft/visual/` (slice worktree, epic worktree, main checkout) and its lifetime relative to
    a5 and worktree removal, how it stays ignored in a project without CRAFT's `.craft/` ignore rule (slice-066's nested
    `.craft/.gitignore`), and that `scripts/tree-dirt-state.sh` accounts for it — `slice-visual-check`,
    `epic-visual-check-gate`.

---

## 7. Carry-Over to Next Clusters

- **Plans are ephemeral**: fully decided (D7 + D8).
- **Universal slice definition (S8)**: resolved (D10/D11/D12).
- **Cross-slice memory (S9)**: resolved by D8.
- **S5, S10**: resolved by D13/D14.
- **C2 (mental overload)**: largely resolved by D15 (bundling + level mix).

### Still open

All clusters from the original inventory are resolved.

#### Parked for a future brainstorm thread
- **Capability / Personality Autoload** — where does the library of language/framework personalities live, how is it lazy-loaded, and does it introduce a third architectural tier between the plugin and project-local layers? Examples: "PHP general" vs. "PHP Symfony" vs. "PHP Laravel"; "Python general" vs. "Python Django" vs. "Python FastAPI". Likely needs composition/inheritance between personalities. Triggers: stack detection at `/prime`, explicit `/persona <name>`, or `intent.md`-declared default. Captured in [`plugin-architecture.md`](./plugin-architecture.md) Section 13 item 8.
