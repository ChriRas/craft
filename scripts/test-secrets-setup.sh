#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# test-secrets-setup.sh — self-contained tests for scripts/secrets-setup.sh (F15, slice-108), the helper that writes
# the human's secret-files and dev-access answers from /craft:onboard and /craft:prime into a project.
#
# It builds throwaway git repos under a temp dir, drives the helper against them and asserts on its key=value output,
# on the files it writes and on what git and the real secrets guard (hooks/secrets-guard.sh) answer: a dev file the
# helper created is judged by a PreToolUse Read event this harness sends itself, never by the helper's GUARD= line
# alone. Every refusal must leave rules.md and .gitignore byte-equal and create no file. The helper carries no copy of
# the section texts or the dev environments: mutated copies of the template and the guard in a plugin tree of their
# own prove it reads them. It also pins the sites that call the helper (onboard's call sites and its sub-procedure,
# prime 4i's plain form) and runs the helper's own call as real Bash events through the guard. Run it directly:
#
#   bash scripts/test-secrets-setup.sh
#
# It writes nothing outside its own mktemp directory (removed on exit). The fixture repos ignore the caller's global
# and system git config.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
HELPER="$SCRIPT_DIR/secrets-setup.sh"
GUARD="$REPO/hooks/secrets-guard.sh"
TEMPLATE="$REPO/templates/rules.md.template"
for f in "$HELPER" "$GUARD" "$TEMPLATE" "$SCRIPT_DIR/example-regions.sh"; do
  [[ -f "$f" ]] || { echo "FATAL: $f not found" >&2; exit 2; }
done

PASS=0
FAIL=0
ok()  { printf '  PASS  %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL  %s\n' "$1"; FAIL=$((FAIL + 1)); }

ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT
mkdir -p "$ROOT/xdg"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 XDG_CONFIG_HOME="$ROOT/xdg"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
CANARY="CANARY-$$-secrets-setup"

RULES_BASE='# Rules

## Stack & Tools

- bash

## Read-Only Context Sources (optional)

(none)

## Self-Verification Settings (optional)

- none
'

new_proj() { # [rules text] → path of a fresh, committed git repo with .claude/project/rules.md
  local d
  d="$(mktemp -d "$ROOT/p.XXXXXX")" && git -C "$d" init -q && mkdir -p "$d/.claude/project" \
    && printf '%s' "${1-$RULES_BASE}" > "$d/.claude/project/rules.md" \
    && git -C "$d" add -A && git -C "$d" commit -qm init && printf '%s' "$d"
}
run() { # project args… → helper output (stdout+stderr); rc in $RC
  local p="$1"; shift
  OUT="$(bash "$HELPER" --project "$p" "$@" 2>&1)"; RC=$?
}
sum() { # files… → one checksum line (missing files count as "-")
  local f
  for f in "$@"; do if [[ -e "$f" ]]; then cksum < "$f"; else echo -; fi; done | tr '\n' ' '
}
guard_read() { # project file → the guard's decision for a Read of it (allow when it prints nothing)
  local ev o
  ev="$(python3 -c 'import json,sys;print(json.dumps({"hook_event_name":"PreToolUse","tool_name":"Read","session_id":"t","tool_input":{"file_path":sys.argv[1]},"cwd":sys.argv[2]}))' "$2" "$1")"
  o="$(printf '%s' "$ev" | CLAUDE_PROJECT_DIR="$1" bash "$GUARD" 2>/dev/null)"
  if [[ -z "$o" ]]; then echo allow; return; fi
  printf '%s' "$o" | python3 -c 'import json,sys;print(json.load(sys.stdin)["hookSpecificOutput"]["permissionDecision"])' 2>/dev/null || echo error
}
heads() { grep -n '^## ' "$1/.claude/project/rules.md" | sed 's/^\([0-9]*\):## \(.*\)$/\2/' | tr '\n' '|'; }
tblock() { # template heading word → the template's section, heading to the line before the next heading, trimmed
  awk -v w="$1" 'index(tolower($0), "## " w) == 1 {on=1; print; next} on && /^## / {exit} on {print}' "$TEMPLATE" \
    | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'
}
rblock() { # project heading word → the same cut of the project's rules.md
  awk -v w="$1" 'index(tolower($0), "## " w) == 1 {on=1; print; next} on && /^## / {exit} on {print}' \
    "$2/.claude/project/rules.md" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'
}
FULL=(--dev-file .env.staging --environment staging --hosts 'staging.example.test, localhost:8000'
      --production-hosts 'app.example.com, api.example.com')

echo "== --check"
P="$(new_proj)"; before="$(sum "$P/.claude/project/rules.md")"
run "$P" --check
{ [[ $RC -eq 10 ]] && [[ "$OUT" == *"SECTION=secret-files STATUS=absent"* ]] && [[ "$OUT" == *"SECTION=dev-access STATUS=absent"* ]] \
  && [[ "$OUT" == *$'\nSTATUS=absent'* ]] && [[ "$(sum "$P/.claude/project/rules.md")" == "$before" ]]; } \
  && ok "no section: both absent, exit 10, rules.md unchanged" || bad "check absent (rc=$RC, out=$OUT)"

P="$(new_proj "$RULES_BASE
## Secret Files

- \`x.key\`
")"
run "$P" --check
{ [[ $RC -eq 10 ]] && [[ "$OUT" == *"SECTION=secret-files STATUS=present"* ]] && [[ "$OUT" == *"SECTION=dev-access STATUS=absent"* ]]; } \
  && ok "only Secret Files (no suffix): secret-files present, dev-access absent" || bad "check partial (rc=$RC, out=$OUT)"

P="$(new_proj "$RULES_BASE
\`\`\`markdown
## Secret Files (optional)
## Dev Access (optional)
\`\`\`
")"
run "$P" --check
{ [[ $RC -eq 10 ]] && [[ "$OUT" == *"SECTION=secret-files STATUS=absent"* ]] && [[ "$OUT" == *"SECTION=dev-access STATUS=absent"* ]]; } \
  && ok "headings inside a fence are examples, not sections" || bad "check fenced (rc=$RC, out=$OUT)"

P="$(new_proj "$RULES_BASE
## secret files (optional)

## DEV ACCESS
")"
run "$P" --check
{ [[ $RC -eq 0 ]] && [[ "$OUT" == *$'\nSTATUS=present'* ]]; } && ok "both present (any case): exit 0" || bad "check present (rc=$RC, out=$OUT)"

run "$ROOT" --check
[[ $RC -eq 4 && "$OUT" == *"ERROR=rules_missing"* ]] && ok "no rules.md: exit 4" || bad "rules missing (rc=$RC, out=$OUT)"

echo "== --apply: a no to both"
P="$(new_proj)"
run "$P" --apply --secret-files none --dev-access none
{ [[ $RC -eq 0 ]] && [[ "$OUT" == *"SECTION=secret-files RESULT=written"* ]] && [[ "$OUT" == *"SECTION=dev-access RESULT=written"* ]] \
  && [[ "$OUT" != *DEV_FILE=* ]] && [[ ! -e "$P/.gitignore" ]]; } && ok "none/none: both sections written, no dev file, no .gitignore" || bad "none/none (rc=$RC, out=$OUT)"
[[ "$(rblock 'secret files' "$P")" == "$(tblock 'secret files')" ]] && [[ "$(rblock 'dev access' "$P")" == "$(tblock 'dev access')" ]] \
  && ok "the written sections equal the template's, placeholder included" || bad "section text differs from the template"
[[ "$(heads "$P")" == "Stack & Tools|Read-Only Context Sources (optional)|Secret Files (optional)|Dev Access (optional)|Self-Verification Settings (optional)|" ]] \
  && ok "placed where the template puts them: before Self-Verification Settings" || bad "placement ($(heads "$P"))"
run "$P" --check
[[ $RC -eq 0 ]] && ok "a no is written: the next --check reports present (not asked again)" || bad "re-check after no (rc=$RC)"
printf 'KEY=%s\n' "$CANARY" > "$P/.env"
[[ "$(guard_read "$P" "$P/.env")" == deny ]] && ok "the guard still denies a default secret (.env) after a no" || bad "guard on .env after none"
[[ "$OUT" == *"SECTION=secret-files STATUS=placeholder"* && "$OUT" == *"SECTION=dev-access STATUS=placeholder"* ]] \
  && ok "a no reads as placeholder (equal to the template)" || bad "placeholder status ($OUT)"
before="$(sum "$P/.claude/project/rules.md")"
run "$P" --apply --secret-files none --dev-access none
{ [[ $RC -eq 0 ]] && [[ "$(sum "$P/.claude/project/rules.md")" == "$before" ]]; } \
  && ok "a no applied again over its placeholder: byte-equal (idempotent)" || bad "idempotent none (rc=$RC, out=$OUT)"
P="$(new_proj "$RULES_BASE
## Secret Files (optional)

- \`own.key\`
")"
before="$(sum "$P/.claude/project/rules.md")"
run "$P" --check
[[ "$OUT" == *"SECTION=secret-files STATUS=present"* ]] && ok "a section with the project's own content reads present" || bad "present status ($OUT)"
run "$P" --apply --secret-files none
{ [[ $RC -eq 3 && "$OUT" == *"ERROR=section_present:secret-files"* ]] && [[ "$(sum "$P/.claude/project/rules.md")" == "$before" ]]; } \
  && ok "a present section is never written again (exit 3, unchanged)" || bad "section_present (rc=$RC, out=$OUT)"

echo "== --apply over a fresh render of the template (onboarding)"
P="$(new_proj "$(cat "$TEMPLATE")
")"
run "$P" --check
{ [[ $RC -eq 0 ]] && [[ "$OUT" == *"secret-files STATUS=placeholder"* ]] && [[ "$OUT" == *"dev-access STATUS=placeholder"* ]]; } \
  && ok "the rendered template: both placeholder, STATUS=present (prime does not ask)" || bad "render check (rc=$RC, out=$OUT)"
hb="$(heads "$P")"
run "$P" --apply --secret-files 'a.key' "${FULL[@]}"
{ [[ $RC -eq 0 ]] && [[ "$(heads "$P")" == "$hb" ]] && [[ "$(grep -c '^## Dev Access' "$P/.claude/project/rules.md")" == 1 ]] \
  && grep -qx -- '- `.env.staging`' "$P/.claude/project/rules.md" && ! grep -q 'no dev access declared' "$P/.claude/project/rules.md" \
  && [[ "$OUT" == *"GUARD=ask"* ]]; } \
  && ok "placeholders replaced where they stand: same headings, one Dev Access, ask" || bad "render apply (rc=$RC, out=$OUT)"
diff <(sed '/^## Secret Files/,/^## Self-Verification/d' "$TEMPLATE") <(sed '/^## Secret Files/,/^## Self-Verification/d' "$P/.claude/project/rules.md") >/dev/null \
  && ok "every other line of the render is unchanged" || bad "render: other lines changed"

echo "== --apply: patterns and a new dev file"
P="$(new_proj)"
mkdir -p "$P/config"; printf 'x\n' > "$P/config/creds.yml"
[[ "$(guard_read "$P" "$P/config/creds.yml")" == allow ]] && ok "premise: config/creds.yml is no secret before the answer" || bad "premise creds.yml"
run "$P" --apply --secret-files 'config/creds.yml, *.p12' "${FULL[@]}" --remember
H='# craft:dev-access environment=staging hosts=staging.example.test,localhost:8000 remember=always'
{ [[ $RC -eq 0 ]] && [[ "$OUT" == *"DEV_FILE=.env.staging RESULT=created"* ]] && [[ "$OUT" == *"GITIGNORE=added"* ]] \
  && [[ "$OUT" == *"HEADER=$H"* ]] && [[ "$OUT" == *"GUARD=ask"* ]] && [[ "$OUT" == *"REASON="* ]]; } \
  && ok "full answers: created, gitignore added, header, GUARD=ask with its reason" || bad "full apply (rc=$RC, out=$OUT)"
[[ "$(cat "$P/.env.staging")" == "$H" ]] && ok "the dev file holds exactly the header line" || bad "dev file content"
[[ "$(stat -f '%Lp' "$P/.env.staging" 2>/dev/null || stat -c '%a' "$P/.env.staging")" == 600 ]] && ok "the dev file is mode 600" || bad "dev file mode"
{ git -C "$P" check-ignore -q -- .env.staging && [[ -z "$(git -C "$P" ls-files -- .env.staging)" ]] \
  && grep -qx '# CRAFT dev access' "$P/.gitignore" && grep -qx '/.env.staging' "$P/.gitignore"; } \
  && ok "gitignored by a # CRAFT dev access block, untracked" || bad "gitignore ($(cat "$P/.gitignore" 2>/dev/null))"
[[ "$(guard_read "$P" "$P/.env.staging")" == ask ]] && ok "a real Read event against the guard: ask" || bad "guard verdict on the created file"
grep -qx -- '- `config/creds.yml`' "$P/.claude/project/rules.md" && grep -qx -- '- `\*.p12`' "$P/.claude/project/rules.md" \
  && ! grep -q 'no project-specific secret files declared' "$P/.claude/project/rules.md" \
  && ok "Secret Files: one backticked bullet per pattern, placeholder replaced" || bad "secret bullets"
{ [[ "$OUT" == *"PATTERN=*.p12 DEFAULT=yes"* ]] && [[ "$(grep -c '^PATTERN=' <<< "$OUT")" == 1 ]]; } \
  && ok "a pattern the guard covers by default is named (PATTERN=… DEFAULT=yes), the other is not" || bad "default pattern note ($OUT)"
grep -qx -- '- `.env.staging`' "$P/.claude/project/rules.md" && grep -qx -- '- Production-Hosts: app.example.com, api.example.com' "$P/.claude/project/rules.md" \
  && ! grep -q 'no dev access declared' "$P/.claude/project/rules.md" \
  && ok "Dev Access: the backticked declaration and the Production-Hosts line" || bad "dev declaration"
mkdir -p "$P/config"; printf 'x\n' > "$P/config/creds.yml"
[[ "$(guard_read "$P" "$P/config/creds.yml")" == deny ]] && ok "the guard denies a file the new (non-default) pattern names" || bad "guard on added pattern"
printf '%s\nAPI_URL=https://staging.example.test/v1\n' "$H" > "$P/.env.staging"
[[ "$(guard_read "$P" "$P/.env.staging")" == ask ]] && ok "with a value filled in by the human: still ask" || bad "guard after fill-in"
printf '%s\nAPI_URL=https://app.example.com/\n' "$H" > "$P/.env.staging"
[[ "$(guard_read "$P" "$P/.env.staging")" == deny ]] && ok "a value on a production host: deny (the tripwire the dialog wrote)" || bad "guard tripwire"

P="$(new_proj)"
run "$P" --apply --dev-file .env.test --environment TEST --hosts localhost --production-hosts none
{ [[ $RC -eq 0 ]] && grep -qx -- '- Production-Hosts: none' "$P/.claude/project/rules.md" \
  && [[ "$(cat "$P/.env.test")" == '# craft:dev-access environment=test hosts=localhost' ]] && [[ "$OUT" == *"GUARD=ask"* ]] \
  && [[ "$OUT" == *"SECTION=secret-files RESULT=untouched"* ]]; } \
  && ok "Production-Hosts none, no remember, env lowercased; Secret Files untouched (later)" || bad "prod none (rc=$RC, out=$OUT)"
run "$P" --check
{ [[ $RC -eq 10 ]] && [[ "$OUT" == *"SECTION=secret-files STATUS=absent"* ]]; } && ok "a later answer stays absent: prime asks again" || bad "later (rc=$RC)"

echo "== --apply: an existing dev file is never opened"
P="$(new_proj)"
printf 'DB_PASS=%s\n' "$CANARY" > "$P/.env.staging"; printf '.env*\n' > "$P/.gitignore"
git -C "$P" add .gitignore && git -C "$P" commit -qm gi
before="$(sum "$P/.env.staging" "$P/.gitignore")"
run "$P" --apply "${FULL[@]}"
{ [[ $RC -eq 0 ]] && [[ "$OUT" == *"DEV_FILE=.env.staging RESULT=exists"* ]] && [[ "$OUT" == *"GITIGNORE=covered"* ]] \
  && [[ "$OUT" == *"HEADER=# craft:dev-access environment=staging"* ]] && [[ "$OUT" == *"GUARD=deny"* ]] && [[ "$OUT" != *REASON=* ]] \
  && [[ "$(sum "$P/.env.staging" "$P/.gitignore")" == "$before" ]] && [[ "$OUT" != *"$CANARY"* ]]; } \
  && ok "exists: byte-equal, covered .gitignore unchanged, header to paste, deny without reason, canary never printed" || bad "exists (rc=$RC, out=$OUT)"

echo "== the guard passes a plain helper call naming an existing dev file (B1)"
# The agent runs the helper through the Bash tool: every case is a real PreToolUse Bash event against the guard, in a
# project where .env.staging exists, holds the canary and is not declared yet (the demo of slice-108, bug B1).
guard_bash() { # cwd command → the guard's decision for a Bash call (allow when it prints nothing)
  local ev o
  ev="$(python3 -c 'import json,sys;print(json.dumps({"hook_event_name":"PreToolUse","tool_name":"Bash","session_id":"t","tool_input":{"command":sys.argv[1]},"cwd":sys.argv[2]}))' "$2" "$1")"
  o="$(printf '%s' "$ev" | CLAUDE_PROJECT_DIR="$1" bash "$GUARD" 2>/dev/null)"
  if [[ -z "$o" ]]; then echo allow; return; fi
  printf '%s' "$o" | python3 -c 'import json,sys;print(json.load(sys.stdin)["hookSpecificOutput"]["permissionDecision"])' 2>/dev/null || echo error
}
P="$(new_proj)"
printf 'DB_PASS=%s\n' "$CANARY" > "$P/.env.staging"
TAILARGS="--environment staging --hosts staging.example.test --production-hosts app.example.com"
CALL="bash \"$HELPER\" --apply --project \"$P\" --dev-file .env.staging $TAILARGS"
[[ "$(guard_bash "$P" "cat .env.staging")" == deny ]] && ok "premise: the existing file is a secret (cat denied)" || bad "premise"
[[ "$(guard_bash "$P" "$CALL")" == allow ]] && ok "the plain helper call passes the guard" || bad "plain call not allowed"
[[ "$(guard_bash "$P" "/bin/bash \"$HELPER\" --apply --project \"$P\" --dev-file .env.staging $TAILARGS")" == allow ]] \
  && ok "bash by an absolute path passes too" || bad "absolute bash"
before="$(sum "$P/.env.staging")"
OUT="$(cd "$P" && bash -c "$CALL" 2>&1)"; RC=$?
{ [[ $RC -eq 0 ]] && [[ "$OUT" == *"DEV_FILE=.env.staging RESULT=exists"* ]] && [[ "$OUT" == *"SECTION=dev-access RESULT=written"* ]] \
  && [[ "$(sum "$P/.env.staging")" == "$before" ]] && [[ "$OUT" != *"$CANARY"* ]]; } \
  && ok "that exact call writes the declaration, the file stays byte-equal, the canary is never printed" || bad "call run (rc=$RC, out=$OUT)"
mkdir -p "$ROOT/fake/scripts"; cp "$HELPER" "$ROOT/fake/scripts/secrets-setup.sh"
dq() { [[ "$(guard_bash "$P" "$2")" == deny ]] && ok "denied: $1" || bad "not denied: $1"; }
dq "'; cat .env.staging' appended" "$CALL ; cat .env.staging"
dq "'&& cat .env.staging' appended" "$CALL && cat .env.staging"
dq "'; echo EXIT=\$?' appended (prime runs the plain form only)" "$CALL; echo \"EXIT=\$?\""
dq "a pipe" "$CALL | cat"
dq "a redirection reading the file" "$CALL < .env.staging"
dq "a substitution" "bash \"$HELPER\" --apply --project \"$P\" --dev-file .env.staging --environment staging --hosts \"\$(cat .env.staging)\" --production-hosts none"
dq "a copy of the helper elsewhere" "bash \"$ROOT/fake/scripts/secrets-setup.sh\" --apply --project \"$P\" --dev-file .env.staging $TAILARGS"
dq "two --dev-file" "$CALL --dev-file .env.staging"
dq "another word naming the file" "bash \"$HELPER\" --apply --project \"$P\" --dev-file .env.staging --environment staging --hosts .env.staging --production-hosts none"
dq "a bash option before the script" "bash -x \"$HELPER\" --apply --project \"$P\" --dev-file .env.staging $TAILARGS"
dq "an assignment before bash" "BASH_ENV=.env.staging bash \"$HELPER\" --apply --project \"$P\" --dev-file .env.staging $TAILARGS"
dq "a relative ./bash" "./bash \"$HELPER\" --apply --project \"$P\" --dev-file .env.staging $TAILARGS"
dq "a glob as the value" "bash \"$HELPER\" --apply --project \"$P\" --dev-file '.env.sta*' $TAILARGS"
dq "the --dev-file=<value> form" "bash \"$HELPER\" --apply --project \"$P\" --dev-file=.env.staging $TAILARGS"
printf 'x\n' > "$P/cert.p12"
[[ "$(guard_bash "$P" "bash \"$HELPER\" --apply --project \"$P\" --secret-files '*.p12'")" == allow ]] \
  && ok "a single quoted default pattern matching an existing file passes (R1-1)" || bad "--secret-files '*.p12' not allowed"
[[ "$(guard_bash "$P" "bash \"$HELPER\" --apply --project \"$P\" --secret-files cert.p12 --dev-file .env.staging $TAILARGS")" == allow ]] \
  && ok "both values naming existing secrets in one plain call pass" || bad "both values not allowed"
dq "an unquoted glob pattern (the shell would expand it)" "bash \"$HELPER\" --apply --project \"$P\" --secret-files *.p12"
dq "two --secret-files" "bash \"$HELPER\" --apply --project \"$P\" --secret-files '*.p12' --secret-files none"
dq "\$ inside double quotes" "bash \"$HELPER\" --apply --project \"$P\" --dev-file .env.staging --environment staging --hosts \"\$H\" --production-hosts none"
dq "an unclosed quote" "bash \"$HELPER\" --apply --project \"$P\" --dev-file .env.staging $TAILARGS '"
Q="$ROOT/Dropbox (Team) & #1/proj"; mkdir -p "$Q"; git -C "$Q" init -q; mkdir -p "$Q/.claude/project"; printf '%s' "$RULES_BASE" > "$Q/.claude/project/rules.md"
printf 'DB_PASS=%s\n' "$CANARY" > "$Q/.env.staging"
QCALL="bash \"$HELPER\" --apply --project \"$Q\" --dev-file .env.staging $TAILARGS"
[[ "$(guard_bash "$Q" "$QCALL")" == allow ]] && ok "a project path with ( ) & # inside quotes passes (R1-2)" || bad "quoted special project path not allowed"
OUT="$(cd "$Q" && bash -c "$QCALL" 2>&1)"; RC=$?
{ [[ $RC -eq 0 ]] && [[ "$OUT" == *"RESULT=exists"* ]] && [[ "$OUT" != *"$CANARY"* ]]; } \
  && ok "that call runs: exists, the canary never printed" || bad "quoted project path run (rc=$RC, out=$OUT)"
dq "an unquoted ( ) in the project path" "bash \"$HELPER\" --apply --project $ROOT/x(y) --dev-file .env.staging $TAILARGS"
grep -q 'nothing appended or wrapped' "$REPO/references/prime.md" \
  && ok "prime 4i prescribes the plain form" || bad "prime 4i plain-form sentence missing"
grep -q 'never retry another way' "$REPO/references/prime.md" \
  && ok "prime 4i routes a denied call to the human" || bad "prime 4i denied-call line missing"
ONB="$REPO/references/onboard.md"
{ grep -q 'secret files and dev access — run the Secrets Setup sub-procedure' "$ONB" \
  && grep -q 'Then run the Secrets Setup sub-procedure' "$ONB"; } \
  && ok "onboard: greenfield and migration both run the Secrets Setup sub-procedure" || bad "onboard call sites"
SEC="$(bash "$SCRIPT_DIR/reference-section.sh" "$ONB" secrets-setup 2>/dev/null)"
{ [[ "$SEC" == *'run `bash "<helper>" --check'* ]] && [[ "$SEC" == *'`absent` **or** `placeholder`'* ]] \
  && [[ "$SEC" == *'offer no **Later**'* ]] && [[ "$SEC" == *'**step 4i**'* ]]; } \
  && ok "onboard's sub-procedure: --check, absent or placeholder, no Later, delegates to prime 4i" || bad "onboard secrets-setup section"

echo "== .gitignore"
P="$(new_proj)"; printf 'node_modules/\n\n# CRAFT dev access\n/.env.other\n' > "$P/.gitignore"
run "$P" --apply "${FULL[@]}"
{ [[ $RC -eq 0 ]] && [[ "$(grep -c '^# CRAFT dev access' "$P/.gitignore")" == 1 ]] && grep -qx '/.env.staging' "$P/.gitignore" \
  && git -C "$P" check-ignore -q -- .env.staging; } && ok "an existing # CRAFT dev access block gets the entry, no second block" || bad "block reuse ($(cat "$P/.gitignore"))"
P="$(new_proj)"; printf '*.local\n' > "$ROOT/xdg-ignore"
OUT="$(git -C "$P" config core.excludesFile "$ROOT/xdg-ignore"; bash "$HELPER" --project "$P" --apply --dev-file dev.local --environment local --hosts localhost --production-hosts none 2>&1)"; RC=$?
{ [[ $RC -eq 0 ]] && [[ "$OUT" == *"GITIGNORE=added"* ]] && grep -qx '/dev.local' "$P/.gitignore"; } \
  && ok "a rule from a personal excludes file does not count: the project rule is added" || bad "global excludes (rc=$RC, out=$OUT)"
P="$(new_proj)"; mkdir -p "$P/sub/.claude/project" && printf '%s' "$RULES_BASE" > "$P/sub/.claude/project/rules.md"
run "$P/sub" --apply --dev-file .env.dev --environment development --hosts dev.example.test --production-hosts none
{ [[ $RC -eq 0 ]] && [[ -f "$P/sub/.gitignore" ]] && git -C "$P" check-ignore -q -- sub/.env.dev && [[ "$OUT" == *"GUARD=ask"* ]]; } \
  && ok "a project in a subdirectory of its repository: its own .gitignore, ignored, ask" || bad "subdir project (rc=$RC, out=$OUT)"
P="$(new_proj)"; printf 'node_modules/\r\n# CRAFT dev access\r\n/.env.other\r\n' > "$P/.gitignore"
run "$P" --apply "${FULL[@]}"
{ [[ $RC -eq 0 ]] && [[ "$(cat "$P/.gitignore")" == $'node_modules/\r\n# CRAFT dev access\r\n/.env.staging\r\n/.env.other\r' ]]; } \
  && ok "a CRLF .gitignore: the entry joins the block with CRLF" || bad "CRLF gitignore ($(od -c "$P/.gitignore" | head -3))"
P="$(new_proj)"; printf '# caf\xe9 latin-1\nbuild/\n' > "$P/.gitignore"; before="$(head -c 18 "$P/.gitignore" | cksum)"
run "$P" --apply "${FULL[@]}"
{ [[ $RC -eq 0 ]] && [[ "$(head -c 18 "$P/.gitignore" | cksum)" == "$before" ]] && grep -qx '/.env.staging' "$P/.gitignore"; } \
  && ok "a .gitignore that is no UTF-8 keeps its bytes" || bad "non-UTF-8 gitignore"
P="$(new_proj)"; before="$(sum "$P/.claude/project/rules.md" "$P/.gitignore")"; chmod 555 "$P/.claude/project"
run "$P" --apply "${FULL[@]}"; chmod 755 "$P/.claude/project"
{ [[ $RC -eq 6 ]] && [[ "$OUT" == *"ERROR=rules_write_failed"* ]] && [[ ! -e "$P/.env.staging" ]] \
  && [[ "$(sum "$P/.claude/project/rules.md" "$P/.gitignore")" == "$before" ]] \
  && [[ -z "$(find "$P/.claude/project" -name '.rules.md.*')" ]]; } \
  && ok "a failed rules.md write puts back .gitignore, removes the created dev file, leaves no temp file" || bad "rules write failure (rc=$RC, out=$OUT)"

echo "== refusals write nothing"
refuse() { # label expected-error-prefix setup-fn args…
  local label="$1" want="$2" setup="$3"; shift 3
  local P b
  P="$(new_proj)"; "$setup" "$P"
  b="$(sum "$P/.claude/project/rules.md" "$P/.gitignore" "$P/.env.staging" "$P/.env.x")"
  run "$P" --apply "$@"
  if [[ $RC -eq 3 || $RC -eq 2 ]] && [[ "$OUT" == *"ERROR=$want"* ]] && [[ "$(sum "$P/.claude/project/rules.md" "$P/.gitignore" "$P/.env.staging" "$P/.env.x")" == "$b" ]]; then
    ok "refused: $label"
  else
    bad "refusal $label (rc=$RC, out=$OUT)"
  fi
}
nop() { :; }
tracked() { printf 'X=1\n' > "$1/.env.staging"; git -C "$1" add -f .env.staging; git -C "$1" commit -qm t; }
negated() { printf '.env*\n!/.env.staging\n' > "$1/.gitignore"; }
symdir() { mkdir -p "$ROOT/elsewhere.$$"; ln -s "$ROOT/elsewhere.$$" "$1/cfg"; }
symfile() { printf 'X=1\n' > "$ROOT/target.$$"; ln -s "$ROOT/target.$$" "$1/.env.x"; }
nogit() { mv "$1/.git" "$1/.git-off"; }
refuse "a tracked dev file" dev_file_tracked tracked "${FULL[@]}"
refuse "a dev file the project un-ignores" dev_file_negated negated "${FULL[@]}"
refuse "an absolute path" dev_file_path nop --dev-file /etc/x.env --environment staging --hosts a --production-hosts none
refuse "a ~ path" dev_file_path nop --dev-file '~/x.env' --environment staging --hosts a --production-hosts none
refuse "a .. path" dev_file_path nop --dev-file ../x.env --environment staging --hosts a --production-hosts none
refuse "a path with a space" dev_file_path nop --dev-file 'my file.env' --environment staging --hosts a --production-hosts none
refuse "a path under .claude/project" dev_file_path nop --dev-file .claude/project/dev.env --environment staging --hosts a --production-hosts none
refuse "a missing directory" dev_file_dir_missing nop --dev-file nodir/.env.x --environment staging --hosts a --production-hosts none
refuse "a symlinked directory" dev_file_symlink symdir --dev-file cfg/.env.x --environment staging --hosts a --production-hosts none
refuse "a symlink as the dev file" dev_file_not_regular symfile --dev-file .env.x --environment staging --hosts a --production-hosts none
refuse "the environment production" environment nop --dev-file .env.x --environment production --hosts a --production-hosts none
refuse "empty hosts" hosts nop --dev-file .env.x --environment staging --hosts ' , ' --production-hosts none
refuse "no Production-Hosts" 'usage: --dev-file needs --production-hosts' nop --dev-file .env.x --environment staging --hosts a
refuse "empty Production-Hosts" production_hosts nop --dev-file .env.x --environment staging --hosts a --production-hosts ' '
refuse "an exception pattern" 'secret_files_exception:!x.key' nop --secret-files 'a.key,!x.key'
refuse "a pattern with a space" secret_files_pattern nop --secret-files 'my key.pem'
refuse "no repository" not_a_git_repo nogit "${FULL[@]}"
refuse "--dev-access none with a dev file" 'usage: --dev-access none excludes' nop --dev-access none "${FULL[@]}"
refuse "an option without --dev-file" 'usage: --hosts needs --dev-file' nop --hosts a
refuse "--apply with no answer" 'usage: --apply needs' nop
refuse "a refused dev file also keeps Secret Files unwritten" environment nop --secret-files none --dev-file .env.x --environment prod --hosts a --production-hosts none

echo "== CRLF and placement"
P="$(new_proj "$(printf '# Rules\r\n\r\n## Stack\r\n\r\n- x\r\n')")"
run "$P" --apply --secret-files none --dev-access none
{ [[ $RC -eq 0 ]] && [[ "$(grep -c $'\r$' "$P/.claude/project/rules.md")" == "$(wc -l < "$P/.claude/project/rules.md" | tr -d ' ')" ]] \
  && [[ "$(heads "$P" | tr -d '\r')" == "Stack|Secret Files (optional)|Dev Access (optional)|" ]]; } \
  && ok "a CRLF rules.md stays CRLF on every line; no Self-Verification: appended at the end" || bad "crlf (rc=$RC)"
P="$(new_proj "$RULES_BASE
## Secret Files (optional)

(none)

## Deployment

- direct
")"
run "$P" --apply --dev-access none
[[ "$(heads "$P")" == "Stack & Tools|Read-Only Context Sources (optional)|Self-Verification Settings (optional)|Secret Files (optional)|Dev Access (optional)|Deployment|" ]] \
  && ok "Dev Access goes directly after an existing Secret Files section" || bad "placement after secret ($(heads "$P"))"

echo "== no copy: the template and the guard are read"
T="$ROOT/plugin"; mkdir -p "$T/scripts" "$T/hooks" "$T/templates"
cp "$HELPER" "$SCRIPT_DIR/example-regions.sh" "$T/scripts/"; cp "$GUARD" "$T/hooks/"
sed 's/(no dev access declared)/(no dev access declared — MUTATED)/' "$TEMPLATE" > "$T/templates/rules.md.template"
P="$(new_proj)"
OUT="$(bash "$T/scripts/secrets-setup.sh" --project "$P" --apply --dev-access none 2>&1)"; RC=$?
{ [[ $RC -eq 0 ]] && grep -q 'MUTATED' "$P/.claude/project/rules.md"; } && ok "a mutated template's text is what gets written (no copy in the helper)" || bad "template binding (rc=$RC, out=$OUT)"
sed 's/^DEV_ENVIRONMENTS = ("local", /DEV_ENVIRONMENTS = ("qa", "local", /' "$GUARD" > "$T/hooks/secrets-guard.sh"
grep -q '"qa", "local"' "$T/hooks/secrets-guard.sh" || bad "mutation fixture: DEV_ENVIRONMENTS line not found in the guard"
P="$(new_proj)"
OUT="$(bash "$T/scripts/secrets-setup.sh" --project "$P" --apply --dev-file .env.qa --environment qa --hosts qa.example.test --production-hosts none 2>&1)"; RC=$?
[[ $RC -eq 0 && "$OUT" == *"RESULT=created"* ]] && ok "an environment added to the guard is accepted (the list is the guard's)" || bad "env binding (rc=$RC, out=$OUT)"
sed 's/(no dev access declared)/(none)\n(no second)/' "$TEMPLATE" | sed 's/^(none)$/(no first)/' > "$T/templates/rules.md.template"
P="$(new_proj)"; b="$(sum "$P/.claude/project/rules.md")"
OUT="$(bash "$T/scripts/secrets-setup.sh" --project "$P" --apply --dev-access none 2>&1)"; RC=$?
{ [[ $RC -eq 5 ]] && [[ "$(sum "$P/.claude/project/rules.md")" == "$b" ]]; } && ok "a template section without exactly one placeholder: exit 5, nothing written" || bad "placeholder guard (rc=$RC, out=$OUT)"

echo "== /bin/bash 3.2"
if [[ -x /bin/bash ]] && [[ "$(/bin/bash -c 'echo ${BASH_VERSINFO[0]}')" -lt 4 ]]; then
  P="$(new_proj)"
  OUT="$(/bin/bash "$HELPER" --project "$P" --apply --secret-files none "${FULL[@]}" 2>&1)"; RC=$?
  { [[ $RC -eq 0 ]] && [[ "$OUT" == *"GUARD=ask"* ]] && [[ "$OUT" != *"line "*": "* ]]; } \
    && ok "under /bin/bash $(/bin/bash -c 'echo $BASH_VERSION'): --apply succeeds with no shell errors" || bad "bash 3.2 run (rc=$RC, out=$OUT)"
else
  echo "  SKIP  no bash < 4 at /bin/bash — old-bash run not exercised"
fi

echo
echo "RESULT: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
