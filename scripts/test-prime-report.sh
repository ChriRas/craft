#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# test-prime-report.sh — self-contained tests for prime-report.sh (slice-094, epic-007): /craft:prime's
# deterministic checks in one call. The helper maps the other helpers' key=value output to prime's status
# lines; this harness forces every outcome through stub helpers and asserts the line prime's Output Format
# defines for it — ✓ / · / ⚠ / incomplete, every ACTION= line when due and never when not, the one abort that
# lists every missing tool — plus the block's order, that nothing is written, and a real run against this repo.
#
#   bash scripts/test-prime-report.sh
#
# Fixtures: a stub plugin root ($ROOT/plugin) whose scripts/ hold stubs printing $ROOT/stubs/<name>.out with
# exit code <name>.rc (the real example-regions.sh is copied: it is the one definition of an example), agents/
# and model-defaults.md fixtures, a stub bin dir for agent-browser / git / gh (fixed versions), a fixture HOME.
# Mutated copies of the helper must go red. It writes nothing outside its own mktemp directory (removed on exit).
#
# The lean prime (slice-096): commands/prime.md stays at or below LEAN_MAX bytes, runs this helper and handles every
# SLOT= name the helper's source prints; every ACTION anchor the source prints has exactly one
# `<!-- craft:anchor <a> -->` line directly above a heading in references/prime.md, and every such anchor is printed
# (both directions). Mutated copies of the two files go red.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
HELPER="$SCRIPT_DIR/prime-report.sh"
[[ -f "$HELPER" ]] || { echo "FATAL: not found: $HELPER" >&2; exit 2; }

PASS=0; FAIL=0
ok()  { printf '  PASS  %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL  %s\n' "$1"; FAIL=$((FAIL + 1)); }

ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT
PLUG="$ROOT/plugin"; STUBS="$ROOT/stubs"; BIN="$ROOT/bin"; P="$ROOT/proj"; FHOME="$ROOT/home"
HELPERS="check-toolchain check-plugin-cache-drift flow-state usage-state ensure-readonly-context ensure-gitignore delete-mode ensure-statusline-tap secrets-setup"

MD="$REPO/model-defaults.md"
ENUM_MARK='<!-- craft:model-enum canonical -->'; SPAWN_MARK='<!-- craft:spawn-enum canonical -->'
ENUM_LINE="$(grep -A1 -xF -- "$ENUM_MARK" "$MD" | sed -n 2p)"
SPAWN_LINE="$(grep -A1 -xF -- "$SPAWN_MARK" "$MD" | sed -n 2p)"
[[ -n "$ENUM_LINE" && -n "$SPAWN_LINE" ]] || { echo "FATAL: no canonical model-value lines in $MD" >&2; exit 2; }
for v in opus sonnet haiku inherit fable; do grep -qF "\`$v\`" <<<"$ENUM_LINE" || { echo "FATAL: the fixtures need '$v' in the enum" >&2; exit 2; }; done

mkdir -p "$BIN"
printf '#!/bin/sh\necho "agent-browser 0.1.0"\n' > "$BIN/agent-browser"
printf '#!/bin/sh\necho "git version 2.0.0"\n' > "$BIN/git"
printf '#!/bin/sh\necho "gh version 3.0.0 (2026-01-01)"\n' > "$BIN/gh"
chmod +x "$BIN"/*

# stub <name> <rc> — the stub's output is read from stdin
stub() { cat > "$STUBS/$1.out"; printf '%s' "$2" > "$STUBS/$1.rc"; }

GREEN_TC='STATUS=ok
BASH_VERSION=5.2.0
PYTHON3_VERSION=3.12.0
AGENT_BROWSER=ok
AGENT_BROWSER_VERSION=0.41.0
AGENT_BROWSER_MIN=0.38.0
AGENT_BROWSER_SOURCE=https://example.invalid/agent-browser
INSTALL_AGENT_BROWSER=brew install agent-browser && agent-browser install
UPGRADE_AGENT_BROWSER=agent-browser upgrade'
GREEN_US='LIMIT_BEFORE=85
LIMIT_DURING=95
LIMIT_SEVEN_DAY=90
LIMIT_ESTIMATED=80
FIVE_HOUR=10
SEVEN_DAY=20
MODE=normal
VERDICT=go
REASON=five_hour 10 % + forecast 0 % ≤ 85 %, seven_day 20 % < 90 %'

# green — a fresh fixture in which every check is green
green() {
  rm -rf "$PLUG" "$STUBS" "$P" "$FHOME"
  mkdir -p "$PLUG/.claude-plugin" "$PLUG/scripts" "$PLUG/agents" "$PLUG/skills/stack-demo" "$STUBS" \
           "$P/.claude/project" "$FHOME"
  printf '{"name":"craft","version":"9.9.9"}\n' > "$PLUG/.claude-plugin/plugin.json"
  cp "$SCRIPT_DIR/example-regions.sh" "$PLUG/scripts/example-regions.sh"
  for h in $HELPERS; do
    printf '#!/usr/bin/env bash\ncat "%s/%s.out"; exit "$(cat "%s/%s.rc")"\n' "$STUBS" "$h" "$STUBS" "$h" > "$PLUG/scripts/$h.sh"
  done
  printf -- '---\nname: alpha\nmodel: opus\n---\nbody\n' > "$PLUG/agents/alpha.md"
  printf -- '---\nname: beta\nmodel: sonnet\n---\nmodel: haiku\n' > "$PLUG/agents/beta.md"
  # the two value lines are read from the repo's model-defaults.md at run time — this harness keeps no copy of them
  printf '# Model Defaults\n\n## Allowed Model Values\n\n%s\n%s\n\n## Spawn-Reachable Values\n\n%s\n%s\n' \
    "$ENUM_MARK" "$ENUM_LINE" "$SPAWN_MARK" "$SPAWN_LINE" > "$PLUG/model-defaults.md"
  printf -- '---\nname: stack-demo\n---\n' > "$PLUG/skills/stack-demo/SKILL.md"
  printf '# Rules\n\n## Stack & Tools\n\n- x\n' > "$P/.claude/project/rules.md"
  printf '%s\n' "$GREEN_TC" | stub check-toolchain 0
  printf 'STATUS=in-sync\nRUNTIME=cache\nDIFF_COUNT=0\n' | stub check-plugin-cache-drift 0
  printf 'MODE=auto\n' | stub flow-state 0
  printf '%s\n' "$GREEN_US" | stub usage-state 0
  printf 'DECLARED=0\nSETTINGS=missing\nSTATUS=present\n' | stub ensure-readonly-context 0
  printf 'ENTRY=.claude/plans/.primed STATUS=covered\nENTRY=.craft/ STATUS=covered\nGITIGNORE=exists\nMISSING=0\nSTATUS=present\n' | stub ensure-gitignore 0
  printf 'MODE=delete\nCLOSED_COUNT=0\nCLOSED_OLDEST_DAYS=-\nHINT=no\n' | stub delete-mode 0
  printf 'SETTINGS=/x/settings.json\nWIRING=ok\nREFRESH=yes\nSTATUS=wired\n' | stub ensure-statusline-tap 0
  printf 'SECTION=secret-files STATUS=present\nSECTION=dev-access STATUS=placeholder\nSTATUS=present\n' | stub secrets-setup 0
}

profile() { printf '# CRAFT Profile\n\n> Preset: balanced\n\n%s\n' "$1" > "$P/.claude/project/craft-profile.md"; }
craft_project() { mkdir -p "$P/.claude-plugin"; printf '{"name":"craft","version":"1.0.0"}\n' > "$P/.claude-plugin/plugin.json"; }

OUT=""; RC=0
SUT="$HELPER"
run() {  # run [--ctx <v>] [--plugin-root <dir>] — the helper under test against the fixture
  local ctx="1.2.3" pr="$PLUG"
  while [[ $# -gt 0 ]]; do case "$1" in --ctx) ctx="$2"; shift 2 ;; --plugin-root) pr="$2"; shift 2 ;; *) shift ;; esac; done
  OUT="$(HOME="$FHOME" PATH="${XBIN:+$XBIN:}$BIN:$PATH" bash "$SUT" --project "$P" --plugin-root "$pr" --context-mode "$ctx" 2>&1)"; RC=$?
}
line()   { if grep -qxF -- "$2" <<<"$OUT"; then ok "$1"; else bad "$1 — expected line: $2"; printf '%s\n' "$OUT" | sed 's/^/        | /'; fi; }
noline() { if grep -qE -- "$2" <<<"$OUT"; then bad "$1 — unexpected match /$2/"; else ok "$1"; fi; }
count()  { local n; n="$(grep -cE -- "$2" <<<"$OUT")"; [[ "$n" == "$3" ]] && ok "$1" || bad "$1 — /$2/ matched $n times, expected $3"; }
rc()     { [[ "$RC" == "$2" ]] && ok "$1" || bad "$1 — exit $RC, expected $2"; }

echo "prime-report harness — $HELPER"

# ======================================================================================================
echo "green block (order and exact lines):"
green; run
rc "green: exit 0" 0
EXPECTED='SLOT=project
✓ CRAFT plugin v9.9.9
SLOT=drift
✓ Tools: context-mode ✓ (1.2.3), agent-browser ✓ (0.41.0), git ✓ (2.0.0), gh ✓ (3.0.0), bash ✓ (5.2.0), python3 ✓ (3.12.0)
SLOT=baseline
✓ Agent models: alpha=opus, beta=sonnet
✓ Language: chat=system, commits=English, comments=English
✓ CRAFT profile: none — plugin defaults (balanced: execution=worktree, commit=on, merge=direct, epic=parallel, permissions=standard, flow=auto)
✓ Autopilot budget: 85/95/90 — five_hour 10 %, seven_day 20 %
✓ Local state gitignored
✓ Statusline tap wired
✓ Secret files / dev access: answered in rules.md

No active slices.

Recommended next: /craft:plan <feature-name> to start a new slice'
[[ "$OUT" == "$EXPECTED" ]] && ok "green: the whole block, byte-equal, in Output Format order" \
  || { bad "green: block differs"; diff <(printf '%s\n' "$EXPECTED") <(printf '%s\n' "$OUT") | sed 's/^/        | /'; }
noline "green: no ACTION= line" '^ACTION='
noline "green: no runtime line outside CRAFT's repo" 'Plugin runtime'
run --ctx ok
line "context-mode answered without a version" "✓ Tools: context-mode ✓, agent-browser ✓ (0.41.0), git ✓ (2.0.0), gh ✓ (3.0.0), bash ✓ (5.2.0), python3 ✓ (3.12.0)"

# ======================================================================================================
echo "tool health (Pre-flight Step 1):"
green; printf 'STATUS=hook-mismatch\nBASH_VERSION=5.2.0\nPYTHON3_VERSION=3.12.0\nHOOK_REMEDY=start Claude Code from a shell with the new bash\n' | stub check-toolchain 10; run
line "hook-mismatch → informational line" "  · Hook bash: start Claude Code from a shell with the new bash"
noline "hook-mismatch is never a ⚠" '⚠ Hook bash'
rc "hook-mismatch does not abort" 0
green; rm "$PLUG/scripts/check-toolchain.sh"; run
line "toolchain helper missing → bash ?, python3 ?" "✓ Tools: context-mode ✓ (1.2.3), agent-browser ✓ (0.1.0), git ✓ (2.0.0), gh ✓ (3.0.0), bash ?, python3 ?"
line "toolchain helper missing → incomplete line" "  ⚠ Toolchain check incomplete: scripts/check-toolchain.sh not found"
green; printf 'ERROR=usage\n' | stub check-toolchain 2; run
line "toolchain exit 2 → incomplete" "  ⚠ Toolchain check incomplete: the helper reported a usage error"
green; printf 'BASH=ok\n' | stub check-toolchain 0; run
line "toolchain without STATUS= → incomplete" "  ⚠ Toolchain check incomplete: the helper printed no STATUS= line"

green; run --ctx missing
rc "context-mode missing → exit 20" 20
line "context-mode missing → its install line" "✗ context-mode is required. Install via \`claude /plugin install context-mode@claude-plugins-official\`. See https://code.claude.com/docs/en/plugins for help."
line "abort → ACTION=abort-missing-tools" "ACTION=abort-missing-tools ANCHOR=tool-health"
noline "abort → no block printed" '^(SLOT=|✓ )'
green; OUT="$(HOME="$FHOME" PATH="$BIN:$PATH" CRAFT_TEST_MISSING="git gh agent-browser" bash "$HELPER" --project "$P" --plugin-root "$PLUG" --context-mode missing 2>&1)"; RC=$?
count "every missing tool listed at once (4)" '^✗ ' 4
line "git missing" "✗ git is required. macOS: \`brew install git\`. Linux: use your distro package manager. Windows: https://git-scm.com/downloads"
line "gh missing" "✗ gh (GitHub CLI) is required. macOS: \`brew install gh\`. Linux: see https://github.com/cli/cli#installation"
line "agent-browser missing → the helper's install command and source (slice-111)" "✗ agent-browser is required. Install: \`brew install agent-browser && agent-browser install\`. Source: https://example.invalid/agent-browser"
count "one ACTION line" '^ACTION=' 1
green; rm "$PLUG/scripts/check-toolchain.sh"
OUT="$(HOME="$FHOME" PATH="$BIN:$PATH" CRAFT_TEST_MISSING="agent-browser" bash "$HELPER" --project "$P" --plugin-root "$PLUG" --context-mode ok 2>&1)"; RC=$?
rc "agent-browser missing, toolchain helper missing → exit 20" 20
line "agent-browser missing without the helper → no invented command, a pointer to the README" "✗ agent-browser is required. Install commands unavailable (the toolchain check did not run) — see the CRAFT README → Requirements."

echo "agent-browser version (slice-111):"
green; run
line "the tools line takes agent-browser's version from the helper (stub binary says 0.1.0)" "✓ Tools: context-mode ✓ (1.2.3), agent-browser ✓ (0.41.0), git ✓ (2.0.0), gh ✓ (3.0.0), bash ✓ (5.2.0), python3 ✓ (3.12.0)"
noline "current version → no agent-browser warning" '⚠ agent-browser'
tc_ab() {  # tc_ab <AGENT_BROWSER lines> — the green toolchain stub with agent-browser's status and version replaced
  { printf '%s\n' "$GREEN_TC" | grep -vE '^AGENT_BROWSER(_VERSION)?='; printf '%b' "$1"; } | stub check-toolchain 0
}
green; tc_ab 'AGENT_BROWSER=too-old\nAGENT_BROWSER_VERSION=0.37.9\n'; run
line "too old → a ⚠ line with the found version, the minimum and the upgrade command" "  ⚠ agent-browser 0.37.9 is older than 0.38.0 — the browser check needs it. Update: \`agent-browser upgrade\`"
line "too old → the tools line still shows the version" "✓ Tools: context-mode ✓ (1.2.3), agent-browser ✓ (0.37.9), git ✓ (2.0.0), gh ✓ (3.0.0), bash ✓ (5.2.0), python3 ✓ (3.12.0)"
rc "too old → no abort, exit 0" 0
noline "too old → no ACTION= line" '^ACTION='
noline "too old → no ✗ line" '^✗ '
green; tc_ab 'AGENT_BROWSER=unknown\n'; run
line "version unknown → a ⚠ line naming the minimum and the upgrade command" "  ⚠ agent-browser version unknown — \`agent-browser --version\` printed none; the browser check needs ≥ 0.38.0. Update: \`agent-browser upgrade\`"
line "version unknown → the tools line without a version" "✓ Tools: context-mode ✓ (1.2.3), agent-browser ✓, git ✓ (2.0.0), gh ✓ (3.0.0), bash ✓ (5.2.0), python3 ✓ (3.12.0)"
rc "version unknown → no abort, exit 0" 0
noline "version unknown → no ACTION= line" '^ACTION='
count "exactly one agent-browser warning" '^  ⚠ agent-browser' 1
noline "no line names the old, non-existent install source" 'sna[d]i'

echo "tool health, continued:"
green; printf 'BASH=too-old\nBASH_VERSION=3.2.57\nBASH_PATH=/bin/bash\nBASH_MIN=5.0\nINSTALL_BASH=brew install bash\nINSTALL_NOTE=then open a new terminal\nPYTHON3=missing\nINSTALL_PYTHON3=brew install python\nSTATUS=missing-tools\n' | stub check-toolchain 20; run
rc "bash too old → exit 20" 20
line "bash too old → install line" "✗ bash ≥ 5.0 is required (found 3.2.57 at /bin/bash). Install: \`brew install bash\`."
line "python3 missing → install line" "✗ python3 is required. Install: \`brew install python\`."
line "INSTALL_NOTE once, after the entries" "  then open a new terminal"
count "INSTALL_NOTE exactly once" 'then open a new terminal' 1
if [[ -x /bin/bash ]] && /bin/bash -c '[ "${BASH_VERSINFO[0]}" -lt 4 ]'; then
  # the abort is how an old bash is reported, so it must run under that bash: ✗ lines, exit 20, no shell error text
  ERR="$ROOT/err"
  OUT="$(HOME="$FHOME" PATH="$BIN:$PATH" /bin/bash "$HELPER" --project "$P" --plugin-root "$PLUG" --context-mode ok 2>"$ERR")"; RC=$?
  rc "under /bin/bash 3.2: the abort still exits 20" 20
  line "under /bin/bash 3.2: the bash line" "✗ bash ≥ 5.0 is required (found 3.2.57 at /bin/bash). Install: \`brew install bash\`."
  [[ ! -s "$ERR" ]] && ok "under /bin/bash 3.2: no stderr text" || { bad "under /bin/bash 3.2: stderr"; sed 's/^/        | /' "$ERR"; }
  green; OUT="$(HOME="$FHOME" PATH="$BIN:$PATH" /bin/bash "$HELPER" --project "$P" --plugin-root "$PLUG" --context-mode ok 2>"$ERR")"; RC=$?
  ! grep -q 'syntax error\|unexpected EOF' "$ERR" && ok "under /bin/bash 3.2: the whole script parses" || { bad "under /bin/bash 3.2: parse error"; sed 's/^/        | /' "$ERR"; }
else
  ok "no /bin/bash 3.2 on this machine — the 3.2 abort case is skipped"
fi
green; printf 'BASH=too-old\nBASH_VERSION=3.2.57\nBASH_PATH=/bin/bash\nBASH_MIN=5.0\nBASH_OFF_PATH=/opt/homebrew/bin/bash\nPATH_REMEDY=put /opt/homebrew/bin first in PATH\nINSTALL_BASH=brew install bash\nPYTHON3=ok\nSTATUS=missing-tools\n' | stub check-toolchain 20; run
line "current bash off PATH → the PATH remedy" "✗ bash ≥ 5.0 is required (found 3.2.57 at /bin/bash). put /opt/homebrew/bin first in PATH."
noline "current bash off PATH → never an install command" 'Install: `brew install bash`'
green; OUT="$(HOME="$FHOME" PATH="$BIN:$PATH" CRAFT_TEST_MISSING="bash" bash "$HELPER" --project "$P" --plugin-root "$PLUG" --context-mode ok 2>&1)"; RC=$?
line "no bash on PATH" "✗ bash is required — none found on PATH. Install a current bash (see the CRAFT README → Requirements)."
rc "no bash on PATH → exit 20" 20

# ======================================================================================================
echo "plugin version (5b) and runtime drift (5c):"
green; printf '{"name":"craft"}\n' > "$PLUG/.claude-plugin/plugin.json"; run
line "manifest without version → malformed" "⚠ CRAFT plugin version unknown — plugin.json malformed"
green; rm "$PLUG/.claude-plugin/plugin.json"; run
line "no manifest anywhere → not found" "⚠ CRAFT plugin version unknown — plugin.json not found"
green; craft_project; run
line "CRAFT repo, in sync" "✓ Plugin runtime = working tree"
green; craft_project; printf 'STATUS=in-sync\nRUNTIME=working-tree\nDIFF_COUNT=0\n' | stub check-plugin-cache-drift 0; run
line "CRAFT repo, loaded in place" "✓ Plugin runtime = working tree (loaded in place)"
green; craft_project; printf 'STATUS=diverged\nRUNTIME=cache\nDIFF_COUNT=5\nDIFF=modified:a.md\nDIFF=added:b.sh\nDIFF=removed:c.md\nDIFF=modified:d.md\nDIFF=modified:e.md\n' | stub check-plugin-cache-drift 10; run
line "diverged, 5 files → first three and …" "⚠ Plugin runtime ≠ working tree — 5 file(s) differ (modified:a.md, added:b.sh, removed:c.md, …); this session runs the plugin at $PLUG. To run the working tree: restart with claude --plugin-dir $P, or release (bump version + push), then /craft:upgrade."
green; craft_project; printf 'STATUS=diverged\nDIFF_COUNT=2\nDIFF=modified:a.md\nDIFF=added:b.sh\n' | stub check-plugin-cache-drift 10; run
line "diverged, 2 files → no …" "⚠ Plugin runtime ≠ working tree — 2 file(s) differ (modified:a.md, added:b.sh); this session runs the plugin at $PLUG. To run the working tree: restart with claude --plugin-dir $P, or release (bump version + push), then /craft:upgrade."
green; craft_project; printf 'STATUS=unknown\nREASON=no git\n' | stub check-plugin-cache-drift 3; run
line "drift unknown → incomplete with REASON" "⚠ Plugin runtime drift check incomplete: no git"
green; craft_project; run --plugin-root ""
line "CRAFT repo, plugin root unresolved → incomplete" "⚠ Plugin runtime drift check incomplete: the plugin root is unresolved"
line "plugin root unresolved → version from the project's manifest" "✓ CRAFT plugin v1.0.0"
green; printf 'STATUS=diverged\nDIFF_COUNT=1\nDIFF=added:x\n' | stub check-plugin-cache-drift 10; run
noline "not CRAFT's repo → never a runtime line" 'Plugin runtime'

# ======================================================================================================
echo "stack-pack (4):"
green; printf '# Rules\n\n## Personality\n\n- **Stack-Pack:** stack-demo\n' > "$P/.claude/project/rules.md"; run
line "declared and shipped → ✓" "✓ Stack-pack stack-demo declared"
green; printf '# Rules\n\n## Personality\n\n- **Stack-Pack:** stack-nope\n' > "$P/.claude/project/rules.md"; run
line "declared, missing → ⚠" "⚠ Stack-pack stack-nope declared but not found — code-near phases run on the Senior-Developer baseline only; add the pack or set Stack-Pack to none"
green; mkdir -p "$FHOME/.claude/craft-personalities/stack-mine"; : > "$FHOME/.claude/craft-personalities/stack-mine/SKILL.md"
printf '# Rules\n\n## Personality\n\n- **Stack-Pack:** `stack-mine`\n' > "$P/.claude/project/rules.md"; run
line "user-added pack → ✓" "✓ Stack-pack stack-mine declared"
green; printf '# Rules\n\n## Personality\n\n- **Stack-Pack:** none\n' > "$P/.claude/project/rules.md"; run
noline "Stack-Pack none → no line" 'Stack-pack'

# ======================================================================================================
echo "agent models (4b):"
ovr() { profile "## Agent Model Overrides

$1"; }
green; ovr '- beta: opus'; run
line "override → resolved + [1 overridden]" "✓ Agent models: alpha=opus, beta=opus  [1 overridden]"
green; ovr '- alpha: opus'; run
line "override equal to the default still counts" "✓ Agent models: alpha=opus, beta=sonnet  [1 overridden]"
green; ovr '<!--
- beta: haiku
-->'; run
line "an override inside an HTML comment block is inert by design" "✓ Agent models: alpha=opus, beta=sonnet"
green; ovr '- gamma: opus'; run
line "unknown agent → warning" "  ⚠ Override for unknown agent 'gamma' — typo or removed agent?"
line "unknown agent → not counted" "✓ Agent models: alpha=opus, beta=sonnet"
green; ovr '- alpha: claude-opus-5'; run
line "full model ID → default stands" "✓ Agent models: alpha=opus, beta=sonnet  [1 overridden]"
line "full model ID → pass-through note" "  · Model values are not verified here — an unrecognised override is dropped at the spawn (see the inert line below), not rejected now."
line "full model ID → inert line" "  ⚠ Override 'alpha: claude-opus-5' is inert — it is dropped at spawn time; CRAFT asks for alpha's own model: opus instead."
[[ "$(grep -n 'Model values are not verified' <<<"$OUT" | cut -d: -f1)" -lt "$(grep -n 'is inert' <<<"$OUT" | cut -d: -f1)" ]] \
  && ok "the note precedes the warnings" || bad "the note does not precede the warnings"
green; ovr '- beta: inherit'; run
line "inherit → inert" "  ⚠ Override 'beta: inherit' is inert — it is dropped at spawn time; CRAFT asks for beta's own model: sonnet instead."
noline "inherit is an alias → no note" 'not verified here'
green; ovr '- alpha: fable'; run
line "fable → resolved" "✓ Agent models: alpha=fable, beta=sonnet  [1 overridden]"
line "fable → cost line" "  ⚠ alpha runs on fable — may bill usage credits instead of your plan's included limits, and a spawn may stall on a consent prompt (5-minute dialogExpiry, then the turn ends); a headless -p run bills without asking. Never selected automatically."
green; ovr '- beta: haiku'; rm "$PLUG/model-defaults.md"; run
line "declaration unreadable → the agent's own model" "✓ Agent models: alpha=opus, beta=sonnet  [1 overridden]"
line "declaration unreadable → its warning" "  ⚠ Could not read model-defaults.md — override reachability unknown; 'beta: haiku' is resolved to the agent's own model, because the spawn resolves the same paths and will drop it (and will say so)."
noline "declaration unreadable → no note, no inert line" 'not verified here|is inert'
green; ovr '- beta: haiku'; printf '# x\n\n## Allowed Model Values\n\nnothing\n' > "$PLUG/model-defaults.md"; run
line "declaration without its marker → unreadable" "  ⚠ Could not read model-defaults.md — override reachability unknown; 'beta: haiku' is resolved to the agent's own model, because the spawn resolves the same paths and will drop it (and will say so)."
green; ovr '- beta haiku'; run
line "malformed override line" "  ⚠ Override line not parseable: '- beta haiku'"
green; ovr '- beta: haiku'; rm "$PLUG/scripts/example-regions.sh"; run
line "example-regions missing → incomplete, no answer of its own" "⚠ Profile, language and agent-model checks incomplete: scripts/example-regions.sh not found"
noline "example-regions missing → no models or profile line" 'Agent models:|CRAFT profile: balanced'
green; rm -rf "$PLUG/agents"; run
line "no agents/ → model resolution disabled" "⚠ Could not locate plugin agents/ directory — model-resolution disabled this session"
noline "no agents/ → no models line" 'Agent models:'

# ======================================================================================================
echo "language (4c) and profile (4d):"
green; profile '## Operational Language

- **Chat:** de
- **Commits:** German'; run
line "language from the profile, defaults for the rest" "✓ Language: chat=de, commits=German, comments=English"
green; profile '## Execution

- **Mode:** in-place

## Commit Policy

- **Auto-commit:** off
- **Co-Authored-By:** on

## Merge Workflow

- **Type:** pull-request
- **Protected-main:** yes
- **Approval:** github-pr-review

## Epic Mode

- **Default:** sequential

## Permissions

- **Scope:** broad'; run
line "every field, protected main, co-authored-by" "✓ CRAFT profile: balanced — execution=in-place, commit=off+coauthored-by, merge=pull-request/protected/github-pr-review, epic=sequential, permissions=broad, flow=auto"
noline "valid profile → no warning" 'CRAFT profile: .*(invalid|unknown|requires)'
green; profile '## Execution

- **Mode:** sideways'; run
line "out-of-enum value → warning with the allowed list" "  ⚠ CRAFT profile: 'Execution → Mode: sideways' invalid — allowed: worktree | in-place."
green; profile '## Shiny

- **Mode:** x'; run
line "unknown block → warning" "  ⚠ CRAFT profile: unknown key 'Shiny' — ignored."
green; profile '## Permissions

- **Scop:** minimal'; run
line "unknown field → warning" "  ⚠ CRAFT profile: unknown key 'Permissions → Scop' — ignored."
green; profile '## Commit Policy

- **Auto-commit:** off'; run
line "Auto-commit off + worktree → constraint warning" "  ⚠ CRAFT profile: Auto-commit=off requires Execution Mode=in-place (the worktree merge model needs per-sub-task commits)."
green; profile '## Slice Flow

- **Mode:** auto

## Autopilot

- **Budget-before-slice:** 85

## Operational Language

- **Chat:** de

## Agent Model Overrides

- alpha: opus'; run
noline "the four expected blocks are never unknown" 'unknown key'
green; profile '## Merge Workflow

- **Protected-main:** no'; run
line "Protected-main no → no /protected segment" "✓ CRAFT profile: balanced — execution=worktree, commit=on, merge=direct, epic=parallel, permissions=standard, flow=auto"
green; profile '```
## Execution
- **Mode:** sideways
```'; run
noline "a fenced example is no content" 'sideways'
green; printf 'MODE=invalid\nWARN=Slice Flow: Mode: sometimes is invalid — allowed: auto | manual.\n' | stub flow-state 0; profile ''; run
line "flow invalid → flow=invalid in the report line" "✓ CRAFT profile: balanced — execution=worktree, commit=on, merge=direct, epic=parallel, permissions=standard, flow=invalid"
line "flow WARN relayed as a profile warning" "  ⚠ CRAFT profile: Slice Flow: Mode: sometimes is invalid — allowed: auto | manual."
green; rm "$PLUG/scripts/flow-state.sh"; run
line "flow helper missing → flow=?" "✓ CRAFT profile: none — plugin defaults (balanced: execution=worktree, commit=on, merge=direct, epic=parallel, permissions=standard, flow=?)"
line "flow helper missing → incomplete line" "  ⚠ CRAFT profile: Slice Flow check incomplete: scripts/flow-state.sh not found"

# ======================================================================================================
echo "autopilot budget (4d item 4):"
us() { printf 'LIMIT_BEFORE=85\nLIMIT_DURING=95\nLIMIT_SEVEN_DAY=90\nLIMIT_ESTIMATED=80\n%s\n' "$1" | stub usage-state 0; }
green; us 'MODE=normal
VERDICT=stop
REASON=five_hour 80 % + forecast 10 % > 85 %'; run
line "normal/stop" "⚠ Autopilot budget: 85/95/90 — an autopilot run would not start a slice now: five_hour 80 % + forecast 10 % > 85 %"
green; us 'MODE=estimated
VERDICT=stop
UNKNOWN=tap replaced
ESTIMATE=last reading 120 s old
REASON=five_hour 85 % ≥ 80 %'; run
line "estimated/stop" "⚠ Autopilot budget: 85/95/90 — no reading in the tap (tap replaced); on the last reading 120 s old an autopilot run would not start a slice now: five_hour 85 % ≥ 80 %"
green; us 'MODE=estimated
VERDICT=go
UNKNOWN=tap replaced
ESTIMATE=last reading 120 s old
FIVE_HOUR=30
SEVEN_DAY=40'; run
line "estimated/go" "· Autopilot budget: 85/95/90 — no reading in the tap (tap replaced); the last reading 120 s old: five_hour ~30 %, seven_day ~40 %, judged against 80 %"
green; us 'MODE=conservative
VERDICT=stop
UNKNOWN=no tap at /x/usage-tap.json'; run
line "conservative, no tap → the wiring hint" "· Autopilot budget: 85/95/90 — no usage reading: no tap at /x/usage-tap.json; an autopilot run would stop after every slice — step 4h offers to wire the statusline tap"
green; us 'MODE=conservative
VERDICT=stop
UNKNOWN=tap 9000 s old'; run
line "conservative, old tap → the refresh hint" "· Autopilot budget: 85/95/90 — no usage reading: tap 9000 s old; the tap is wired — a session's statusline refreshes it"
green; us 'WARN=Autopilot: Budget-before-slice: 200 is invalid — kept 85.
MODE=normal
VERDICT=go
FIVE_HOUR=1
SEVEN_DAY=2'; run
line "budget WARN relayed as a profile warning" "  ⚠ CRAFT profile: Autopilot: Budget-before-slice: 200 is invalid — kept 85."
green; printf 'ERROR=python3_not_found\n' | stub usage-state 3; run
line "no VERDICT= → incomplete" "⚠ Autopilot budget check incomplete: python3_not_found"

# ======================================================================================================
echo "read-only context (4e):"
green; printf 'DECLARED=2\nROOT=/a STATUS=present\nROOT=/b STATUS=present\nSTATUS=present\n' | stub ensure-readonly-context 0; run
line "all trusted" "✓ Read-only context: 2 connected project(s) trusted + research/ (convention)"
noline "all trusted → no offer" 'ACTION=offer-readonly'
green; printf 'DECLARED=3\nROOT=/a STATUS=present\nROOT=/b STATUS=absent\nROOT=/c STATUS=absent\nSTATUS=absent\n' | stub ensure-readonly-context 10; run
line "some absent → M of N" "⚠ Read-only context: 2 of 3 connected project(s) not yet readable"
line "some absent → the offer" "ACTION=offer-readonly-apply ANCHOR=read-only-context"
line "the offer names its helper" "DATA=offer-readonly-apply HELPER=$PLUG/scripts/ensure-readonly-context.sh"
green; printf 'ERROR=settings_unparseable\n' | stub ensure-readonly-context 4; run
line "helper error → incomplete" "⚠ Read-only context check incomplete: settings_unparseable"

# ======================================================================================================
echo "local-state gitignore (4f):"
green; printf 'ENTRY=.claude/plans/.primed STATUS=absent\nENTRY=.craft/ STATUS=absent\nENTRY=.claude/plans/.closed/ STATUS=covered\nMISSING=2\nSTATUS=absent\n' | stub ensure-gitignore 10; run
line "absent → the paths" "⚠ Local state not gitignored: .claude/plans/.primed, .craft/"
line "absent → the offer" "ACTION=offer-gitignore-apply ANCHOR=local-state-gitignore"
line "the offer names its paths" "DATA=offer-gitignore-apply PATHS=.claude/plans/.primed, .craft/"
green; printf 'ENTRY=.craft/ STATUS=negated\nTRACKED=.claude/settings.local.json\nSTATUS=present\n' | stub ensure-gitignore 0; run
line "negated → kept visible" "  · .craft/ kept visible — your .gitignore un-ignores it (!rule); left as is"
line "tracked → the untrack hint" "  ⚠ .claude/settings.local.json is tracked by git — ignoring does not untrack it; review, then git rm --cached .claude/settings.local.json"
noline "present → no offer" 'ACTION=offer-gitignore'
green; printf 'ERROR=not_a_git_repo\n' | stub ensure-gitignore 4; run
line "helper error → incomplete" "⚠ Local-state gitignore check incomplete: not_a_git_repo"

# ======================================================================================================
echo "delete-safe (4g):"
green; printf 'MODE=move\nRULE=Bash(rm:*)\nRULE_KIND=deny\nRULE_SOURCE=/u/settings.json\nHINT=no\n' | stub delete-mode 0; run
line "move by rule" "✓ Delete-safe mode: deny rule Bash(rm:*) in /u/settings.json — closed plans move to .claude/plans/.closed/"
green; printf 'MODE=move\nREASON=unparseable:/u/settings.json\nHINT=no\n' | stub delete-mode 0; run
line "move by doubt" "✓ Delete-safe mode: settings could not be read (unparseable:/u/settings.json) — closed plans move to .claude/plans/.closed/"
green; printf 'MODE=delete\nHINT=yes\nCLOSED_COUNT=12\nCLOSED_OLDEST_DAYS=40\nHINT_CMD=find .claude/plans/.closed -type f -delete\n' | stub delete-mode 0; run
noline "delete mode → no mode line" 'Delete-safe mode'
line "hint → its line" "  ⚠ .claude/plans/.closed/ holds 12 closed plan(s), the oldest 40 day(s) old — empty it when you no longer need them:"
line "hint → the print action" "ACTION=print-cleanup-hint ANCHOR=delete-safe"
line "hint → the command, verbatim" "DATA=print-cleanup-hint CMD=find .claude/plans/.closed -type f -delete"
green; printf 'nothing\n' | stub delete-mode 2; run
line "no MODE= → incomplete" "⚠ Delete-safe check incomplete: no MODE= line"

# ======================================================================================================
echo "statusline tap (4h):"
green; printf 'SETTINGS=%s/settings.json\nCURRENT=\nPROPOSED=sh /m/statusline-tap.sh\nREFRESH=no\nSTATUS=absent\n' "$FHOME" | stub ensure-statusline-tap 10; run
line "absent → · line" "· Statusline tap absent: no tap in your statusline — an autopilot run would stop after every slice"
line "absent → the offer" "ACTION=offer-statusline-apply ANCHOR=statusline-tap"
line "the offer: settings file" "DATA=offer-statusline-apply SETTINGS=$FHOME/settings.json"
line "the offer: the file does not exist yet" "DATA=offer-statusline-apply SETTINGS_EXISTS=no"
line "the offer: empty CURRENT" "DATA=offer-statusline-apply CURRENT="
line "the offer: PROPOSED" "DATA=offer-statusline-apply PROPOSED=sh /m/statusline-tap.sh"
line "the offer: REFRESH" "DATA=offer-statusline-apply REFRESH=no"
green; printf 'SETTINGS=/s.json\nCURRENT=sh /cache/statusline-tap.sh sh /home/statusline-tap.sh\nTAP_CURRENT=/cache/statusline-tap.sh\nPROPOSED=sh /m/statusline-tap.sh\nREFRESH=yes\nSTATUS=misrouted\n' | stub ensure-statusline-tap 10; run
line "misrouted → names TAP_CURRENT, not CURRENT" "⚠ Statusline tap misrouted: the tap runs from \`/cache/statusline-tap.sh\`, which moves or disappears — the marketplace clone's is the stable one"
line "misrouted → the offer" "ACTION=offer-statusline-apply ANCHOR=statusline-tap"
green; printf 'SETTINGS=/s.json\nREFRESH=no\nSTATUS=no-refresh\n' | stub ensure-statusline-tap 10; run
line "no-refresh" "⚠ Statusline tap no-refresh: \`refreshInterval\` is missing, the reading goes stale while a run waits on a builder"
green; printf 'STATUS=tap-missing\nREASON=no marketplace clone\n' | stub ensure-statusline-tap 11; run
line "tap-missing → no offer, the upgrade hint" "· Statusline tap: no marketplace clone — run /craft:upgrade, then /craft:prime"
noline "tap-missing → no offer" 'ACTION=offer-statusline'
green; printf 'OVERRIDDEN_BY=/p/.claude/settings.json\nOVERRIDDEN_BY=/u/x.json\nOVERRIDE_WIRED=yes\nSTATUS=overridden\n' | stub ensure-statusline-tap 11; run
line "overridden, wired there → the first OVERRIDDEN_BY" "✓ Statusline tap wired in /p/.claude/settings.json"
green; printf 'OVERRIDDEN_BY=/p/.claude/settings.json\nOVERRIDE_WIRED=no\nSTATUS=overridden\n' | stub ensure-statusline-tap 11; run
line "overridden, not wired" "· Statusline tap: /p/.claude/settings.json sets its own statusLine, which wins over your user settings — wire the tap there by hand if you want it"
green; printf 'STATUS=unrecognized\nREASON=statusLine is not a command\n' | stub ensure-statusline-tap 11; run
line "unrecognized" "⚠ Statusline tap: statusLine is not a command"
noline "unrecognized → no offer" 'ACTION='
green; printf 'ERROR=python3_not_found\n' | stub ensure-statusline-tap 3; run
line "helper error → incomplete" "⚠ Statusline tap check incomplete: python3_not_found"

# ======================================================================================================
echo "secret files and dev access (4i):"
green; printf 'SECTION=secret-files STATUS=absent\nSECTION=dev-access STATUS=absent\nSTATUS=absent\n' | stub secrets-setup 10; run
line "both absent → · line naming both" "· Secret files / dev access not asked yet: rules.md has no ## Secret Files, ## Dev Access — the secrets guard runs on its defaults"
line "both absent → the offer" "ACTION=offer-secrets-setup ANCHOR=secrets-setup"
line "the offer: HELPER" "DATA=offer-secrets-setup HELPER=$PLUG/scripts/secrets-setup.sh"
line "the offer: MISSING names both" "DATA=offer-secrets-setup MISSING=secret-files dev-access"
green; printf 'SECTION=secret-files STATUS=placeholder\nSECTION=dev-access STATUS=absent\nSTATUS=absent\n' | stub secrets-setup 10; run
line "only dev access absent → names only it" "· Secret files / dev access not asked yet: rules.md has no ## Dev Access — the secrets guard runs on its defaults"
line "only dev access absent → MISSING=dev-access" "DATA=offer-secrets-setup MISSING=dev-access"
green; printf 'SECTION=secret-files STATUS=placeholder\nSECTION=dev-access STATUS=placeholder\nSTATUS=present\n' | stub secrets-setup 0; run
line "a placeholder (an earlier no) → ✓, not asked again" "✓ Secret files / dev access: answered in rules.md"
noline "placeholder → no offer" 'ACTION=offer-secrets-setup'
green; printf 'ERROR=example_regions_failed\n' | stub secrets-setup 5; run
line "helper error → incomplete" "⚠ Secret files / dev access check incomplete: example_regions_failed"
noline "helper error → no offer" 'ACTION=offer-secrets-setup'
green; rm -f "$PLUG/scripts/secrets-setup.sh"; run
line "helper missing → incomplete" "⚠ Secret files / dev access check incomplete: scripts/secrets-setup.sh not found"

# ======================================================================================================
echo "ACTION lines follow the block:"
green; printf 'ENTRY=.craft/ STATUS=absent\nSTATUS=absent\n' | stub ensure-gitignore 10
printf 'SETTINGS=/s.json\nREFRESH=no\nSTATUS=no-refresh\n' | stub ensure-statusline-tap 10; run
last_slot="$(grep -n '^Recommended next: ' <<<"$OUT" | cut -d: -f1)"; first_action="$(grep -n '^ACTION=' <<<"$OUT" | head -n 1 | cut -d: -f1)"
[[ -n "$last_slot" && -n "$first_action" && "$first_action" -gt "$last_slot" ]] && ok "every ACTION= line comes after the block" || bad "an ACTION= line sits inside the block"
count "two offers, two ACTION lines" '^ACTION=' 2
noline "no stray key=value line in the block" '^(STATUS|MODE|ERROR|WARN)='

# ======================================================================================================
echo "read-only and usage:"
green; profile '## Execution

- **Mode:** worktree'
sum_before="$(cd "$ROOT" && find proj plugin home -type f -exec cksum {} + | sort)"
run
sum_after="$(cd "$ROOT" && find proj plugin home -type f -exec cksum {} + | sort)"
[[ "$sum_before" == "$sum_after" ]] && ok "the helper writes nothing (project, plugin root, HOME unchanged)" || bad "the helper changed a fixture file"
OUT="$(bash "$HELPER" --project "$P" --plugin-root "$PLUG" 2>&1)"; RC=$?
rc "no --context-mode → usage error" 2
OUT="$(bash "$HELPER" --project "$P" --context-mode ok 2>&1)"; RC=$?
rc "no --plugin-root → usage error" 2

# ======================================================================================================
echo "active slices, stale slices, recommendation (prime steps 6–8):"
export CRAFT_TEST_TODAY=2026-12-09
# sp <slice-id> <title> <status> <started> [extra frontmatter lines] [sub-task lines] — a slice plan fixture
sp() {
  mkdir -p "$P/.claude/plans"
  printf '# Slice %s — %s\n\n> Status: %s\n> Slice-ID: %s\n> Started: %s\n> Phase: %s\n%s\n## Sub-Tasks\n\n%s\n\n## Decisions\n' \
    "${1#slice-}" "$2" "$3" "$1" "$4" "${PH:-4}" "${5:-}" "${6:-- [x] a
- [ ] b}" > "$P/.claude/plans/$1-$2.md"
}
# ep <epic-id> <title> <entry lines> — an epic plan fixture
ep() {
  mkdir -p "$P/.claude/plans"
  printf '# Epic %s — %s\n\n> Status: planning\n> Epic-ID: %s\n> Started: 2026-12-01\n\n## Slice Decomposition\n\n%s\n' \
    "${1#epic-}" "$2" "$1" "$3" > "$P/.claude/plans/$1-demo.md"
}
landed() { mkdir -p "$P/.claude/project/slices"; printf '# Slice\n' > "$P/.claude/project/slices/$1.md"; }
BLK='> Blocked-status: testing
> Blocker-type: prerequisite-work'

green; sp slice-001 alpha implementing 2026-12-08; run
line "one: the header" "Active slices:"
line "one: its line" '  → slice-001 "alpha" — Phase 4 (Build), 1/2 sub-tasks done'
line "one: continue it" "Recommended next: continue slice-001 (Phase 4) → /craft:continue to resume"
noline "one: SLOT=slices is gone" '^SLOT=slices$'

green; sp slice-001 alpha implementing 2026-12-08; sp slice-002 beta testing 2026-12-08; run
line "several: pick one" "Multiple active slices — pick one to focus: /craft:continue <slice-NNN>"
noline "several: no single recommendation" '^Recommended next:'
line "several: the second line" '  → slice-002 "beta" — Phase 5 (Test), 1/2 sub-tasks done'

green; sp slice-001 alpha implementing 2026-12-08; sp slice-002 beta review 2026-12-08 '> Handoff active: yes'; run
line "handoff: the marker" '  → slice-002 "beta" — Phase 6 (Recap), 1/2 sub-tasks done  ⊹ handoff'
line "handoff: the warning" "⚠ Handoff waiting for slice-002 — a previous session ended with /craft:handoff."
line "handoff: wins" "Recommended next: /craft:continue slice-002 → the handoff summary will be loaded."

green; sp slice-001 alpha implementing 2026-11-20; sp slice-002 beta testing 2026-12-08; run
line "stale: flagged" "⚠ slice-001 untouched for 19 days — resume or discard?"
line "stale: resolve it first" "Recommended next: resolve stale slice-001 (resume or /craft:abort) before continuing"
green; sp slice-001 alpha implementing 2026-12-01; run
line "stale: 8 days > 7 (default)" "⚠ slice-001 untouched for 8 days — resume or discard?"
green; sp slice-001 alpha implementing 2026-12-02; run
noline "stale: 7 days is not older than 7" 'untouched'
green; PH=9 sp slice-001 alpha committing 2026-11-01; run
noline "stale: never in Phase 9 (committing)" 'untouched'
green; PH=9 sp slice-001 alpha awaiting-approval 2026-11-01; run
noline "stale: never in Phase 9 (fallback number)" 'untouched'
line "label: fallback carries the raw status" '  → slice-001 "alpha" — Phase 9 (Commit) · awaiting-approval, 1/2 sub-tasks done'
green; printf '# Rules\n\n## Self-Verification Settings (optional)\n\n- **Stale slice threshold:** 30 days\n' > "$P/.claude/project/rules.md"
sp slice-001 alpha implementing 2026-11-20; run
noline "stale: the threshold from rules.md (30 days)" 'untouched'
green; printf '# Rules\n\n```\n## Self-Verification Settings\n- **Stale slice threshold:** 30 days\n```\n' > "$P/.claude/project/rules.md"
sp slice-001 alpha implementing 2026-11-20; run
line "stale: a threshold in a fence is an example" "⚠ slice-001 untouched for 19 days — resume or discard?"
green; printf '# Rules\n\n## Self-Verification Settings\n\n- **Stale slice threshold:** soon\n' > "$P/.claude/project/rules.md"
sp slice-001 alpha implementing 2026-12-01; run
line "stale: an invalid threshold is reported" "⚠ rules.md: Stale slice threshold 'soon' is not a number of days — using 7"
line "stale: … and the default holds" "⚠ slice-001 untouched for 8 days — resume or discard?"

green; sp slice-002 beta blocked 2026-12-08 "$BLK
> Blocked-on: slice-900"; run
line "blocked: phase from Blocked-status, marker, orphan" '  → slice-002 "beta" — Phase 5 (Test), 1/2 sub-tasks done  ⛔ blocked → slice-900 (prerequisite-work) · ⚠ orphan'
line "blocked: the ⛔ line" "⛔ slice-002 blocked on slice-900 (prerequisite-work) · ⚠ orphan."
line "blocked only: unblock" "Recommended next: /craft:unblock slice-002 → resume | re-plan | abort (or resolve the prerequisite)."
green; sp slice-001 alpha implementing 2026-12-08; sp slice-002 beta blocked 2026-12-08 "$BLK
> Blocked-on: slice-900"; run
line "blocked + one active: the ⛔ line" "⛔ slice-002 blocked on slice-900 (prerequisite-work) · ⚠ orphan."
line "blocked + one active: co-fires with continue" "Recommended next: continue slice-001 (Phase 4) → /craft:continue to resume"
green; sp slice-001 alpha implementing 2026-12-08; sp slice-002 beta blocked 2026-12-08 "$BLK
> Blocked-on: slice-001"; run
line "blocked: a prerequisite with a live plan is no orphan" "⛔ slice-002 blocked on slice-001 (prerequisite-work)."
green; landed slice-900-x; sp slice-002 beta blocked 2026-12-08 "$BLK
> Blocked-on: slice-900"; run
line "blocked: a landed prerequisite" "⛔ slice-002 blocked on slice-900 (prerequisite-work) — the prerequisite has landed; /craft:unblock may just confirm."
green; sp slice-002 beta blocked 2026-12-08 "$BLK
> Blocked-on: (pending — infra slice)"; run
noline "blocked: a pending marker is never an orphan" 'orphan'
green; sp slice-002 beta blocked 2026-12-08 '> Blocked-status: implementing
> Blocker-type: external
> Blocked-on: vendor API key'; run
line "blocked: free text, external" "⛔ slice-002 blocked on vendor API key (external)."

green; PH=6 sp slice-001 alpha paused 2026-12-08; run
line "label: paused falls back to Phase:" '  → slice-001 "alpha" — Phase 6 (Recap) · paused, 1/2 sub-tasks done'
green; PH=12 sp slice-001 alpha weird 2026-12-08; run
line "label: an out-of-range Phase" '  → slice-001 "alpha" — Phase 12 (?) · weird, 1/2 sub-tasks done'
green; sp slice-001 alpha implementing 2026-12-08 '' '- [x] a
```
- [ ] an example
```
- [x] b'; run
line "sub-tasks: a fenced checkbox is an example" '  → slice-001 "alpha" — Phase 4 (Build), 2/2 sub-tasks done'
green; sp slice-001 alpha implementing 2026-12-08; sed -i.bak 's/$/\r/' "$P/.claude/plans/slice-001-alpha.md"; rm -f "$P/.claude/plans/"*.bak; run
line "CRLF plan" '  → slice-001 "alpha" — Phase 4 (Build), 1/2 sub-tasks done'
green; sp slice-001 alpha implementing 2026-12-08; printf '# Notes\n\nno frontmatter\n' > "$P/.claude/plans/junk.md"; run
line "unreadable: named" "⚠ slice plan junk.md unreadable — skipping"
line "unreadable: the others still count" "Recommended next: continue slice-001 (Phase 4) → /craft:continue to resume"

green; for i in 01 02 03 04 05 06 07 08 09 10; do sp "slice-0$i" "s$i" implementing "2026-12-$i"; done; run
count "collapse: eight slice lines" '^  → slice-' 8
line "collapse: the rest in one line" "  + 2 more slices (run /craft:status for full list)"
noline "collapse: the oldest are the ones folded" 'slice-001 "s01"|slice-002 "s02"'

green; run
line "none: no active slices" "No active slices."
line "none: plan new work" "Recommended next: /craft:plan <feature-name> to start a new slice"
green; cp "$SCRIPT_DIR/epic-entry-link.sh" "$PLUG/scripts/"; landed slice-001-first
ep epic-003 Demo '- [ ] slice-001 — first — the first
- [ ] second — the second'; run
line "epic: its line" '  → epic-003 "Demo" — 1/2 entries landed'
line "epic: the next entry is the recommendation" "Recommended next: /craft:plan second → plans epic-003's next entry"
noline "epic: an epic plan is no slice" '^Active slices:'
green; cp "$SCRIPT_DIR/epic-entry-link.sh" "$PLUG/scripts/"; landed slice-001-first; landed slice-002-second
ep epic-003 Demo '- [ ] slice-001 — first — the first
- [ ] slice-002 — second — the second'; run
line "epic: every entry landed → commit closes it" "Recommended next: /craft:commit → closes epic-003 (every entry landed)"
green; ep epic-003 Demo '- [ ] second — the second'; run
line "epic: no epic-entry-link.sh → said so" '  → epic-003 "Demo" — entries could not be read'
line "epic: … and the generic recommendation" "Recommended next: /craft:plan <feature-name> to start a new slice"
green; sp slice-001 alpha implementing 2026-12-08; rm -f "$PLUG/scripts/example-regions.sh"; run
line "no example-regions.sh: the scan says so" "⚠ Active-slice scan incomplete: scripts/example-regions.sh not found"
noline "no example-regions.sh: no slice line" '^  → slice-'
green; sp slice-001 alpha implementing ''; run
line "no Started: listed, never stale" '  → slice-001 "alpha" — Phase 4 (Build), 1/2 sub-tasks done'
noline "no Started: no stale line" 'untouched'
green; sp slice-001 alpha implementing 2026-12-08; printf '# Slice 002 — beta\n' > "$P/.claude/plans/slice-002-beta.md"; chmod 000 "$P/.claude/plans/slice-002-beta.md"; run
chmod 644 "$P/.claude/plans/slice-002-beta.md"
line "unreadable file: named" "⚠ slice plan slice-002-beta.md unreadable — skipping"
green; sp slice-001 alpha implementing 2026-12-08; sp slice-003 gamma testing 2026-12-08; sp slice-002 beta blocked 2026-12-08 "$BLK
> Blocked-on: slice-900"; run
line "blocked + several: the ⛔ line" "⛔ slice-002 blocked on slice-900 (prerequisite-work) · ⚠ orphan."
line "blocked + several: co-fires with pick one" "Multiple active slices — pick one to focus: /craft:continue <slice-NNN>"
green; printf '#!/usr/bin/env bash\nexit 1\n' > "$PLUG/scripts/epic-entry-link.sh"; ep epic-003 Demo '- [ ] second — the second'; run
line "epic: resolve failing → said so" '  → epic-003 "Demo" — entries could not be read'
green; cp "$SCRIPT_DIR/epic-entry-link.sh" "$PLUG/scripts/"; landed slice-001-first
ep epic-003 Demo '- [ ] slice-001 — first — the first
* [ ] second — the second'; run
line "epic: a line resolve ignored is named" '  → epic-003 "Demo" — 1/1 entries landed · 1 line(s) not read as entries'
noline "epic: … and the epic is not offered for closing" 'closes epic-003'
green; cp "$SCRIPT_DIR/epic-entry-link.sh" "$PLUG/scripts/"; landed slice-001-first
ep epic-003 Demo '- [ ] slice-001 — first — the first
- [ ] second — the second'
OUT="$(cd "$ROOT" && CLAUDE_PROJECT_DIR="$REPO" HOME="$FHOME" PATH="$BIN:$PATH" bash "$HELPER" --project "$P" --plugin-root plugin --context-mode ok 2>&1)"
line "epic: --project wins over CLAUDE_PROJECT_DIR, a relative --plugin-root works" '  → epic-003 "Demo" — 1/2 entries landed'
XBIN="$ROOT/xbin"; mkdir -p "$XBIN"; REAL_PY="$(command -v python3)"
printf '#!/usr/bin/env bash\ncase "$2" in *"Status -> phase label"*) echo "Traceback: boom"; exit 3 ;; esac\nexec "%s" "$@"\n' "$REAL_PY" > "$XBIN/python3"; chmod +x "$XBIN/python3"
green; sp slice-001 alpha implementing 2026-12-08; run; XBIN=""
line "python step failing → said so" "⚠ Active-slice scan incomplete: the python3 step failed (exit 3)"
noline "python step failing → no traceback in the block" 'Traceback'

# the Status -> label map is bound to commands/status.md -> Phase label, both tables, both directions
labels_of_status_md() {  # labels_of_status_md <status.md> — the tables, as --labels prints them
  awk '/^### Phase label/{p=1;next} /^### /{p=0} p' "$1" | python3 -c '
import re, sys
for line in sys.stdin:
    cells = [c.strip() for c in line.strip().strip("|").split("|")]
    if len(cells) != 4: continue
    for k, v in ((cells[0], cells[1]), (cells[2], cells[3])):
        if re.fullmatch(r"`[a-z-]+`", k) and v.startswith("Phase "): print("STATUS %s=%s" % (k.strip("`"), v))
        elif re.fullmatch(r"\d", k): print("PHASE %s=%s" % (k, v))
' | sort
}
SCRIPT_LABELS="$(bash "$HELPER" --labels | sort)"
SM_LABELS="$(labels_of_status_md "$REPO/commands/status.md")"
[[ -n "$SM_LABELS" && "$SCRIPT_LABELS" == "$SM_LABELS" ]] && ok "labels: the map equals commands/status.md → Phase label (both directions)" \
  || { bad "labels: the map and status.md differ"; diff <(printf '%s\n' "$SM_LABELS") <(printf '%s\n' "$SCRIPT_LABELS") | sed 's/^/        | /'; }
[[ "$(grep -c '^STATUS ' <<<"$SM_LABELS")" -eq 8 && "$(grep -c '^PHASE ' <<<"$SM_LABELS")" -eq 9 ]] \
  && ok "labels: status.md's tables read as 8 statuses + 9 phases" || bad "labels: status.md's tables did not parse as expected"
sed 's/| Phase 4 (Build) |/| Phase 4 (Builder) |/' "$REPO/commands/status.md" > "$ROOT/status-mut.md"
[[ "$(labels_of_status_md "$ROOT/status-mut.md")" != "$SCRIPT_LABELS" ]] && ok "labels: a changed status.md row goes red" || bad "labels: a changed status.md row stayed green"

# ======================================================================================================
echo "mutations (a mapping removed must go red):"
mutant() {  # mutant <name> <sed expression> <setup function> <expected line>
  local m="$ROOT/mutant.sh"
  sed "$2" "$HELPER" > "$m"
  if cmp -s "$m" "$HELPER"; then bad "mutation '$1' changed nothing — the fixture is stale"; return; fi
  green; "$3"; SUT="$m"; run; SUT="$HELPER"
  if grep -qxF -- "$4" <<<"$OUT"; then bad "mutation '$1' stayed green"; else ok "mutation '$1' goes red"; fi
}
setup_gi()   { printf 'ENTRY=.craft/ STATUS=absent\nSTATUS=absent\n' | stub ensure-gitignore 10; }
setup_hook() { printf 'STATUS=hook-mismatch\nBASH_VERSION=5.2.0\nPYTHON3_VERSION=3.12.0\nHOOK_REMEDY=r\n' | stub check-toolchain 10; }
setup_neg()  { printf 'ENTRY=.craft/ STATUS=negated\nSTATUS=present\n' | stub ensure-gitignore 0; }
setup_inert(){ ovr '- alpha: inherit'; }
setup_tap()  { printf 'SETTINGS=/s.json\nCURRENT=a b\nTAP_CURRENT=/c/t.sh\nSTATUS=misrouted\n' | stub ensure-statusline-tap 10; }
setup_sec()  { printf 'SECTION=secret-files STATUS=absent\nSECTION=dev-access STATUS=present\nSTATUS=absent\n' | stub secrets-setup 10; }
mutant "gitignore offer dropped"  '/action offer-gitignore-apply local-state-gitignore/d' setup_gi "ACTION=offer-gitignore-apply ANCHOR=local-state-gitignore"
mutant "hook line dropped"        '/Hook bash: /d' setup_hook "  · Hook bash: r"
mutant "negated mapping dropped"  's/STATUS=negated/STATUS=never/' setup_neg "  · .craft/ kept visible — your .gitignore un-ignores it (!rule); left as is"
mutant "inert line dropped"       '/is inert — it is dropped/d' setup_inert "  ⚠ Override 'alpha: inherit' is inert — it is dropped at spawn time; CRAFT asks for alpha's own model: opus instead."
mutant "secrets offer dropped"    '/action offer-secrets-setup secrets-setup/d' setup_sec "ACTION=offer-secrets-setup ANCHOR=secrets-setup"
mutant "a present section asked"  's|STATUS=absent\$/|STATUS=[a-z]*$/|' setup_sec "DATA=offer-secrets-setup MISSING=secret-files"
mutant "TAP_CURRENT read as CURRENT" 's/kv TAP_CURRENT/kv CURRENT/' setup_tap "⚠ Statusline tap misrouted: the tap runs from \`/c/t.sh\`, which moves or disappears — the marketplace clone's is the stable one"

setup_p9()    { PH=9 sp slice-001 alpha committing 2026-11-01; }
setup_cofire(){ sp slice-001 alpha implementing 2026-12-08; sp slice-002 beta blocked 2026-12-08 "$BLK
> Blocked-on: slice-900"; }
setup_fence() { sp slice-001 alpha implementing 2026-12-08 '' '- [x] a
```
- [ ] an example
```
- [x] b'; }
mutant "Phase-9 stale exemption dropped" 's/ and n != 9$//' setup_p9 "Recommended next: continue slice-001 (Phase 9) → /craft:continue to resume"
mutant "blocked no longer co-fires"      's/elif blocked and not workable:/elif blocked:/' setup_cofire "Recommended next: continue slice-001 (Phase 4) → /craft:continue to resume"
mutant "plans read without example-regions" 's/bash "$SL_RG" blank markdown "$f" >/cat "$f" >/' setup_fence '  → slice-001 "alpha" — Phase 4 (Build), 2/2 sub-tasks done'

# ======================================================================================================
echo "real run against this repo (the working tree as plugin root):"
git_before="$(git -C "$REPO" status --porcelain 2>/dev/null)"
OUT="$(bash "$HELPER" --project "$REPO" --plugin-root "$REPO" --context-mode ok 2>&1)"; RC=$?
git_after="$(git -C "$REPO" status --porcelain 2>/dev/null)"
rc "real run: exit 0" 0
[[ "$git_before" == "$git_after" ]] && ok "real run: git status unchanged" || bad "real run: the working tree changed"
slots="$(grep '^SLOT=' <<<"$OUT" | paste -sd ' ' -)"
[[ "$slots" == "SLOT=project SLOT=drift SLOT=baseline" ]] && ok "real run: the three slots, in order" || bad "real run: slots are '$slots'"
ver="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$REPO/.claude-plugin/plugin.json")"
line "real run: the plugin version from plugin.json" "✓ CRAFT plugin v$ver"
count "real run: one Tools line" '^✓ Tools: context-mode ✓, ' 1
count "real run: one language line" '^✓ Language: ' 1
count "real run: one profile line" '^✓ CRAFT profile: ' 1
count "real run: one budget line" 'Autopilot budget' 1
count "real run: one statusline line" 'Statusline tap' 1
count "real run: one secret files line" 'Secret files / dev access' 1
agents_line="$(grep '^✓ Agent models: ' <<<"$OUT")"
missing_agents=""
for f in "$REPO"/agents/*.md; do a="$(basename "$f" .md)"; grep -q "[ ,]$a=" <<<" ${agents_line#*: }" || missing_agents+=" $a"; done
[[ -n "$agents_line" && -z "$missing_agents" ]] && ok "real run: the models line names every agent in agents/" || bad "real run: models line misses:$missing_agents"
noline "real run: no incomplete check" 'incomplete'
count "real run: one slice section" '^(Active slices:|No active slices\.)$' 1
count "real run: one recommendation" '^(Recommended next: |Multiple active slices — )' 1
order_ok=yes; prev=0
for pfx in '✓ CRAFT plugin v' '✓ Tools: ' '✓ Agent models: ' '✓ Language: ' '✓ CRAFT profile: ' 'Autopilot budget' 'Statusline tap' 'Secret files / dev access'; do
  n="$(grep -nF -- "$pfx" <<<"$OUT" | head -n 1 | cut -d: -f1)"
  if [[ -z "$n" || "$n" -le "$prev" ]]; then order_ok=no; break; fi; prev="$n"
done
[[ "$order_ok" == yes ]] && ok "real run: the status lines in Output Format order" || bad "real run: line order broken at '$pfx'"
RP="$ROOT/realproj"; mkdir -p "$RP/.claude/project"
first_agent="$(basename "$(ls "$REPO"/agents/*.md | head -n 1)" .md)"
printf '# Rules\n' > "$RP/.claude/project/rules.md"
printf '# CRAFT Profile\n\n> Preset: balanced\n\n## Agent Model Overrides\n\n- %s: inherit\n' "$first_agent" > "$RP/.claude/project/craft-profile.md"
OUT="$(bash "$HELPER" --project "$RP" --plugin-root "$REPO" --context-mode ok 2>&1)"; RC=$?
count "real model-defaults.md: an inherit override reads as inert" "^  ⚠ Override '$first_agent: inherit' is inert" 1
noline "real model-defaults.md: its declarations are readable" 'Could not read model-defaults.md'

echo "== the lean prime.md and its reference (slice-096)"
# lean_errs <root>: one ERR line per broken binding of <root>/commands/prime.md, <root>/references/prime.md and
# <root>/scripts/prime-report.sh. The ACTION anchors and SLOT names are read off the script source, never listed here.
LEAN_MAX=4500
LEAN_SECTION_MAX=3900   # context-mode cuts one tool output above ~4 KB (lean-prime.md)
lean_errs() {
  local r="$1" pm="$1/commands/prime.md" ref="$1/references/prime.md" sc="$1/scripts/prime-report.sh" size a s want have
  size="$(wc -c < "$pm" | tr -d ' ')"
  [[ "$size" -le "$LEAN_MAX" ]] || echo "ERR commands/prime.md is $size bytes, the ceiling is $LEAN_MAX"
  grep -qF 'scripts/prime-report.sh' "$pm" && grep -qF -- '--context-mode' "$pm" || echo "ERR commands/prime.md does not run prime-report.sh"
  want="$( { grep -oE '(^ *|[;&|{(] *)action [a-z-]+ [a-z-]+' "$sc" | grep -oE 'action [a-z-]+ [a-z-]+$' | awk '{print $3}'; grep -oE "printf 'ACTION=[a-z-]+ ANCHOR=[a-z-]+" "$sc" | sed 's/.*ANCHOR=//'; } | sort -u)"
  have="$(grep -oE '^<!-- craft:anchor [a-z-]+ -->$' "$ref" | awk '{print $3}' | sort)"
  [[ -n "$want" ]] || echo "ERR no ACTION anchor read off prime-report.sh"
  for a in $want; do [[ "$(grep -cx "$a" <<<"$have")" -eq 1 ]] || echo "ERR anchor $a: printed by the script, not exactly once in references/prime.md"; done
  for a in $have; do grep -qx "$a" <<<"$want" || echo "ERR anchor $a in references/prime.md is printed by no ACTION= line"; done
  for s in $(grep -oE 'SLOT=[a-z]+' "$sc" | sort -u); do grep -qF -- "\`$s\`" "$pm" || echo "ERR commands/prime.md does not handle $s"; done
  # Every section through the one reader (scripts/reference-section.sh, slice-099), which prime.md must call: a section
  # starts with its heading (the reader refuses an anchor that is not above one) and stays under context-mode's ~4 KB
  # output cut (design record) — in bytes, with no exemption.
  local sect n
  grep -qF 'scripts/reference-section.sh' "$pm" || echo "ERR commands/prime.md does not read its sections through reference-section.sh"
  for a in $have; do
    sect="$(bash "$r/scripts/reference-section.sh" "$ref" "$a" 2>&1)" || { echo "ERR the extraction of $a failed: $sect"; continue; }
    [[ "$sect" =~ ^\#\#+\  ]] || echo "ERR the extraction of $a does not start with its heading"
    n="$(printf '%s\n' "$sect" | wc -c | tr -d ' ')"
    [[ "$n" -le "$LEAN_SECTION_MAX" ]] || echo "ERR the extraction of $a is $n bytes, over $LEAN_SECTION_MAX"
  done
}
lean_copy() { rm -rf "$1"; mkdir -p "$1/commands" "$1/references" "$1/scripts"
  cp "$REPO/commands/prime.md" "$1/commands/"; cp "$REPO/references/prime.md" "$1/references/"; cp "$HELPER" "$1/scripts/"
  cp "$REPO/scripts/reference-section.sh" "$REPO/scripts/example-regions.sh" "$1/scripts/"; }
errs="$(lean_errs "$REPO")"
[[ -z "$errs" ]] && ok "prime.md ≤ $LEAN_MAX bytes, runs the script, handles every SLOT; every ACTION anchor once in references/prime.md, and back" \
  || while IFS= read -r l; do bad "${l#ERR }"; done <<<"$errs"
LM="$ROOT/lean"
lean_red() { # <what> <needle in the ERR text>
  local e; e="$(lean_errs "$LM")"
  grep -qF -- "$2" <<<"$e" && ok "RED as it must: $1" || bad "stayed green: $1 (${e:-no ERR})"; }
lean_copy "$LM"; head -c "$((LEAN_MAX + 1))" /dev/zero | tr '\0' 'x' >> "$LM/commands/prime.md"
lean_red "prime.md grown over the ceiling" "the ceiling is $LEAN_MAX"
lean_copy "$LM"; awk '!/^<!-- craft:anchor statusline-tap -->$/' "$REPO/references/prime.md" > "$LM/references/prime.md"
lean_red "an ACTION anchor removed from references/prime.md" "anchor statusline-tap: printed by the script"
lean_copy "$LM"; printf '<!-- craft:anchor no-such-action -->\n### 9z. Nothing\n' >> "$LM/references/prime.md"
lean_red "an anchor no ACTION= line prints" "anchor no-such-action in references/prime.md"
lean_copy "$LM"; sed 's/`SLOT=drift`/`SLOT-drift`/' "$REPO/commands/prime.md" > "$LM/commands/prime.md"
lean_red "a SLOT handler removed from prime.md" "does not handle SLOT=drift"
lean_copy "$LM"; sed 's/prime-report\.sh/prime-rep.sh/g' "$REPO/commands/prime.md" > "$LM/commands/prime.md"
lean_red "prime.md no longer runs the script" "does not run prime-report.sh"
lean_copy "$LM"; awk '/^#### 4h\. Removing/ {next} {print}' "$REPO/references/prime.md" > "$LM/references/prime.md"
lean_red "the statusline-tap section grown over the output cut" "the extraction of statusline-tap is"
lean_copy "$LM"; sed 's/reference-section\.sh/ref-sect.sh/g' "$REPO/commands/prime.md" > "$LM/commands/prime.md"
lean_red "prime.md no longer reads through the reader" "does not read its sections through reference-section.sh"
lean_copy "$LM"; awk '{print} /^<!-- craft:anchor delete-safe -->$/ {getline; print "plain line"; print}' "$REPO/references/prime.md" > "$LM/references/prime.md"
lean_red "an anchor no longer directly above its heading" "the extraction of delete-safe failed"
lean_copy "$LM"; printf '[[ -n x ]] && action offer-hidden hidden-anchor\n' >> "$LM/scripts/prime-report.sh"
lean_red "an action call after && whose anchor has no section" "anchor hidden-anchor: printed by the script"

echo "== the knowledge index (slice-097)"
KI="$REPO/scripts/knowledge-index.sh"
KF="$ROOT/ki"
ki_fixture() { # <dir> — intent with decoy headings, rules with ## Stack & Tools at line 12, roadmap
  rm -rf "$1"; mkdir -p "$1/.claude/project"
  printf '%s\n' '# Intent' '' '## Product Vision' 'text' '```markdown' '## Not A Heading' '```' '<!--' \
    '## Commented Heading' '-->' '### Sub heading' '## Non-Goals' 'none' > "$1/.claude/project/intent.md"
  { printf '# Rules\n'; for n in 2 3 4 5 6 7 8 9 10 11; do printf 'line %s\n' "$n"; done
    printf '%s\n' '## Stack & Tools' '- Shell: bash' '' '## Code Conventions' '- conv one' '- conv two' '' '' \
      '## Tabus (Anti-Patterns)' '- no tabu one' '' '## Deployment' 'direct'; } > "$1/.claude/project/rules.md"
  printf '%s\n' '# Roadmap' '' '## Backlog' '- x' > "$1/.claude/project/roadmap.md"
}
ki_big() { # <n> — n lines of filler, one line each
  local i; for ((i = 1; i <= $1; i++)); do printf -- '- a rule line long enough to fill the budget quickly, number %s\n' "$i"; done
}
# ki_errs <helper> — every fixture case; one ERR line per broken case, nothing when all hold
ki_errs() {
  local h="$1" out rc exp f sum1 sum2
  ki_fixture "$KF"
  sum1="$(cd "$KF" && find . -type f -exec cksum {} + | sort)"
  out="$(bash "$h" --project "$KF")"; rc=$?
  sum2="$(cd "$KF" && find . -type f -exec cksum {} + | sort)"
  [[ "$sum1" == "$sum2" ]] || echo "ERR the helper changed the fixture"
  [[ $rc -eq 0 ]] || echo "ERR rc=$rc on the fixture"
  exp="KNOWLEDGE=.claude/project/intent.md LINES=13 BYTES=$(wc -c < "$KF/.claude/project/intent.md" | tr -d ' ')
HEADING=.claude/project/intent.md:3 ## Product Vision
HEADING=.claude/project/intent.md:12 ## Non-Goals
KNOWLEDGE=.claude/project/rules.md LINES=24 BYTES=$(wc -c < "$KF/.claude/project/rules.md" | tr -d ' ')
HEADING=.claude/project/rules.md:12 ## Stack & Tools
HEADING=.claude/project/rules.md:15 ## Code Conventions
HEADING=.claude/project/rules.md:20 ## Tabus (Anti-Patterns)
HEADING=.claude/project/rules.md:23 ## Deployment
KNOWLEDGE=.claude/project/roadmap.md LINES=4 BYTES=$(wc -c < "$KF/.claude/project/roadmap.md" | tr -d ' ')
HEADING=.claude/project/roadmap.md:3 ## Backlog
SECTION=.claude/project/rules.md:20-21 ## Tabus (Anti-Patterns)
$(sed -n '20,21p' "$KF/.claude/project/rules.md")
END_SECTION=## Tabus (Anti-Patterns)
SECTION=.claude/project/rules.md:15-17 ## Code Conventions
$(sed -n '15,17p' "$KF/.claude/project/rules.md")
END_SECTION=## Code Conventions"
  [[ "$out" == "$exp" ]] || echo "ERR the index differs from the expected block (decoy headings, ###, order, sections)"
  grep -qx 'HEADING=.claude/project/rules.md:12 ## Stack & Tools' <<<"$out" && [[ ${#out} -lt 4000 ]] || echo "ERR the plan's one-line assertion fails"
  # roadmap missing → no line
  mv "$KF/.claude/project/roadmap.md" "$KF/roadmap.bak"
  out="$(bash "$h" --project "$KF")"
  grep -q 'roadmap' <<<"$out" && echo "ERR a missing roadmap.md still gets a line"
  # a missing section → its ⚠ line
  sed -i.bak '20,22d' "$KF/.claude/project/rules.md"
  out="$(bash "$h" --project "$KF")"
  grep -qxF '⚠ .claude/project/rules.md has no `## Tabus (Anti-Patterns)` section' <<<"$out" || echo "ERR a missing Tabus section has no ⚠ line"
  grep -q '^SECTION=.*Code Conventions' <<<"$out" || echo "ERR Code Conventions lost with Tabus missing"
  # intent.md / rules.md missing → ERROR=, exit 1
  for f in intent rules; do
    ki_fixture "$KF"; mv "$KF/.claude/project/$f.md" "$KF/$f.bak"
    out="$(bash "$h" --project "$KF")"; rc=$?
    [[ $rc -eq 1 ]] && grep -q "^ERROR=.claude/project/$f.md missing" <<<"$out" || echo "ERR $f.md missing: rc=$rc"
  done
  # CRLF
  ki_fixture "$KF"; for f in intent rules roadmap; do sed -i.bak 's/$/'$'\r''/' "$KF/.claude/project/$f.md"; rm -f "$KF/.claude/project/$f.md.bak"; done
  out="$(bash "$h" --project "$KF")"
  { grep -qx 'HEADING=.claude/project/rules.md:12 ## Stack & Tools' <<<"$out" && grep -q '^SECTION=.claude/project/rules.md:20-21 ## Tabus' <<<"$out" \
    && ! grep -q 'Not A Heading' <<<"$out"; } || echo "ERR CRLF files are not indexed alike"
  # the budget: an oversized Code Conventions is a range, the Tabus stay in full
  ki_fixture "$KF"
  { head -n 17 "$KF/.claude/project/rules.md"; ki_big 80; tail -n +18 "$KF/.claude/project/rules.md"; } > "$KF/r.tmp" && mv "$KF/r.tmp" "$KF/.claude/project/rules.md"
  out="$(bash "$h" --project "$KF")"
  { [[ $(printf '%s\n' "$out" | wc -c) -le 3900 ]] && grep -q '^SECTION=.*Tabus' <<<"$out" \
    && grep -qx 'SECTION_RANGE=.claude/project/rules.md:15-97 ## Code Conventions' <<<"$out" \
    && grep -qxF '⚠ Code Conventions exceed the index budget — read .claude/project/rules.md lines 15-97' <<<"$out"; } \
    || echo "ERR an oversized Code Conventions is not given as a range within the budget"
  # both oversized → both ranges, one ⚠ naming both
  { head -n 101 "$KF/.claude/project/rules.md"; ki_big 80; tail -n +102 "$KF/.claude/project/rules.md"; } > "$KF/r.tmp" && mv "$KF/r.tmp" "$KF/.claude/project/rules.md"
  out="$(bash "$h" --project "$KF")"
  { [[ $(printf '%s\n' "$out" | wc -c) -le 3900 ]] && ! grep -q '^SECTION=' <<<"$out" \
    && grep -qxF '⚠ Tabus (Anti-Patterns) / Code Conventions exceed the index budget — read .claude/project/rules.md lines 100-181, 15-97' <<<"$out"; } \
    || echo "ERR two oversized sections are not both ranges within the budget"
  # the wanted section is the last of rules.md, trailing blank lines after it
  ki_fixture "$KF"; head -n 19 "$KF/.claude/project/rules.md" > "$KF/r.tmp"
  printf '%s\n' '## Tabus (Anti-Patterns)' '- last tabu' '' '' >> "$KF/r.tmp"; mv "$KF/r.tmp" "$KF/.claude/project/rules.md"
  out="$(bash "$h" --project "$KF")"
  [[ "$out" == *"SECTION=.claude/project/rules.md:20-21 ## Tabus (Anti-Patterns)"$'\n'"$(sed -n '20,21p' "$KF/.claude/project/rules.md")"$'\n'"END_SECTION=## Tabus (Anti-Patterns)"* ]] \
    || echo "ERR a wanted section that is the last of rules.md is not printed byte-equal"
  # trailing blanks on a wanted heading
  ki_fixture "$KF"; sed -i.bak 's/^## Code Conventions$/## Code Conventions   /' "$KF/.claude/project/rules.md"; rm -f "$KF/.claude/project/rules.md.bak"
  out="$(bash "$h" --project "$KF")"
  { grep -q '^SECTION=.claude/project/rules.md:15-17 ## Code Conventions$' <<<"$out" && ! grep -q '^⚠' <<<"$out"; } \
    || echo "ERR a wanted heading with trailing blanks is not found"
  # an unclosed fence before the Tabus is named
  ki_fixture "$KF"; sed -i.bak '19s/^$/```/' "$KF/.claude/project/rules.md"; rm -f "$KF/.claude/project/rules.md.bak"
  out="$(bash "$h" --project "$KF")"
  grep -qxF '⚠ .claude/project/rules.md:19 opens a fence that never closes — no heading after it is indexed' <<<"$out" \
    || echo "ERR an unclosed fence is not named"
  # an oversized index: the output stays within the budget, the Tabus in full, the headings left out counted
  ki_fixture "$KF"; for ((i = 1; i <= 150; i++)); do printf '## Goal heading number %s\n' "$i"; done >> "$KF/.claude/project/intent.md"
  out="$(bash "$h" --project "$KF")"
  { [[ $(printf '%s\n' "$out" | wc -c) -le 3900 ]] && grep -q '^SECTION=.claude/project/rules.md:20-21 ## Tabus' <<<"$out" \
    && grep -q "^⚠ [0-9]* more headings exceed the index budget — grep -n '^## ' .claude/project/intent.md" <<<"$out" \
    && grep -q '^KNOWLEDGE=.claude/project/roadmap.md' <<<"$out"; } \
    || echo "ERR an oversized index is not cut to the budget (Tabus kept, headings counted)"
}
errs="$(ki_errs "$KI")"
[[ -z "$errs" ]] && ok "knowledge-index.sh: headings byte-exact (fence / comment block / ### not indexed), sections byte-equal (the last one too), missing file / section, trailing blanks, unclosed fence, CRLF, budget (sections and an oversized index), read-only" \
  || bad "knowledge-index.sh fixture cases: $errs"
if [[ -x /bin/bash ]]; then
  ki_fixture "$KF"
  [[ "$(/bin/bash "$KI" --project "$KF")" == "$(bash "$KI" --project "$KF")" ]] && ok "knowledge-index.sh: /bin/bash ($(/bin/bash -c 'echo $BASH_VERSION')) prints the same index" \
    || bad "knowledge-index.sh differs under /bin/bash"
fi
out="$(bash "$KI" --project "$REPO")"; rc=$?
{ [[ $rc -eq 0 ]] && [[ $(printf '%s\n' "$out" | wc -c) -le 3900 ]] && grep -q '^HEADING=.claude/project/rules.md:[0-9]* ## Stack & Tools$' <<<"$out" \
  && grep -q '^SECTION=.claude/project/rules.md:[0-9-]* ## Tabus (Anti-Patterns)$' <<<"$out"; } \
  && ok "knowledge-index.sh on this repo: $(printf '%s\n' "$out" | wc -c | tr -d ' ') bytes, the Tabus in full" || bad "knowledge-index.sh on this repo (rc=$rc)"
# pins: prime.md and plan.md use the index and read no knowledge file whole
pin_errs() { # <prime.md> <plan.md>
  grep -q 'knowledge-index\.sh' "$1" || echo "ERR prime.md does not run knowledge-index.sh"
  grep -qE '`\.claude/project/(intent|rules|roadmap)\.md`,|and `CLAUDE\.md` if present' "$1" && echo "ERR prime.md still loads the knowledge files whole"
  grep -q 'CLAUDE.md is in the session already' "$1" || echo "ERR prime.md does not say CLAUDE.md is not read"
  grep -q 'knowledge-index\.sh' "$2" || echo "ERR plan.md does not run knowledge-index.sh"
  grep -qF '`Read` `.claude/project/intent.md` and `.claude/project/rules.md`' "$2" && echo "ERR plan.md still reads intent.md and rules.md whole"
}
errs="$(pin_errs "$REPO/commands/prime.md" "$REPO/commands/plan.md")"
[[ -z "$errs" ]] && ok "prime.md and plan.md run the index and read no knowledge file whole" || bad "pins: $errs"
KM="$ROOT/ki-mut"; mkdir -p "$KM"
ki_red() { # <what> <mutated helper>
  local e; e="$(ki_errs "$2")"
  [[ -n "$e" ]] && ok "RED as it must: $1" || bad "stayed green: $1"
}
cp "$KI" "$KM/knowledge-index.sh"; cp "$REPO/scripts/example-regions.sh" "$KM/"
sed 's/bash "\$RG" blank markdown "\$PROJECT\/\$f"/cat "$PROJECT\/$f"/' "$KI" > "$KM/knowledge-index.sh"
ki_red "the helper ignores example regions (a fenced ## counted)" "$KM/knowledge-index.sh"
sed 's/-le "\$BUDGET"/-le 999999/' "$KI" > "$KM/knowledge-index.sh"
ki_red "the helper's budget check removed" "$KM/knowledge-index.sh"
sed 's/\/\^## \//\/\^##\//' "$KI" > "$KM/knowledge-index.sh"
ki_red "the helper indexes ### headings too" "$KM/knowledge-index.sh"
cp "$REPO/commands/prime.md" "$KM/prime.md"; printf '2. Load `.claude/project/intent.md`, `.claude/project/rules.md` and `CLAUDE.md` if present.\n' >> "$KM/prime.md"
[[ -n "$(pin_errs "$KM/prime.md" "$REPO/commands/plan.md")" ]] && ok "RED as it must: prime.md reads the knowledge files whole again" || bad "stayed green: prime.md full read"

echo
echo "prime-report: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
