#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# test-secrets-guard.sh — self-contained tests for the secrets guard (F11, slice-106): the PreToolUse hook
# hooks/secrets-guard.sh, its hooks.json registration and the rule sentence it is paired with. Run it directly:
#
#   bash scripts/test-secrets-guard.sh
#
# The fixture project holds REAL secret files, each carrying one canary value. Every case feeds a real PreToolUse
# event into the hook and asserts the verdict (deny / allow) AND that the canary appears in no output of the hook
# (stdout, stderr). Every case runs twice — under the bash this harness runs in and under /bin/bash (3.2 on macOS) —
# and a run that prints anything on stderr fails (a 3.2 run skips a failing command and carries on green).
# The pins bind TEXT: the hooks.json entry (its own entry, matcher, onFailure block, the quoted command), the
# header's default lists against the hook's own (`--defaults`), and the marked rule sentence
# (`<!-- craft:secrets-rule canonical -->` in skills/senior-developer/SKILL.md, one bound copy in each agents/*.md,
# no other site). Mutated copies of each pinned file must go red; the unchanged tree is the positive control.
# What this harness cannot show: that Claude Code honors the deny and `onFailure` at run time — the headless probe
# (slice-106 Phase 5) shows that. It writes nothing outside its own mktemp directory (removed on exit).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
HOOK="$REPO_ROOT/hooks/secrets-guard.sh"
HOOKS_JSON="$REPO_ROOT/hooks/hooks.json"
BASELINE="$REPO_ROOT/skills/senior-developer/SKILL.md"
OLD_BASH=/bin/bash

PASS=0
FAIL=0
ok()  { printf '  PASS  %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL  %s\n' "$1"; FAIL=$((FAIL + 1)); }
command -v python3 >/dev/null 2>&1 || { echo "FATAL: python3 is required" >&2; exit 2; }
[[ -x "$OLD_BASH" ]] || { echo "FATAL: $OLD_BASH not found" >&2; exit 2; }
[[ -f "$HOOK" ]] || { echo "FATAL: hooks/secrets-guard.sh is missing" >&2; echo "RESULT: 0 passed, 1 failed"; exit 1; }

ROOT="$(mktemp -d)"
trap 'chmod -R u+w "$ROOT" 2>/dev/null; rm -rf "$ROOT"' EXIT
ROOT="$(cd "$ROOT" && pwd -P)"
P="$ROOT/proj"
CANARY="CANARY-$(python3 -c 'import secrets; print(secrets.token_hex(6))')"

LEGS=("$(command -v bash)" "$OLD_BASH")

# --- the fixture project ----------------------------------------------------------------------------------------
mkdir -p "$P/.claude/project" "$P/config" "$P/certs" "$P/src" "$P/docs" "$P/tools/.env/bin" "$P/deploy" "$P/home/.ssh"
put() { printf '%s\n' "$2" > "$P/$1"; }
put .env               "API_KEY=$CANARY"
put .env.local         "DB_PASSWORD=$CANARY"
put prod.env           "TOKEN=$CANARY"
put .envrc             "export SECRET=$CANARY"
put .env.example       "API_KEY=changeme"
put .env.dist          "API_KEY="
put config/id_rsa      "-----BEGIN OPENSSH PRIVATE KEY----- $CANARY"
put config/id_rsa.pub  "ssh-ed25519 AAAA public"
put home/.ssh/id_ed25519 "-----BEGIN OPENSSH PRIVATE KEY----- $CANARY"
put certs/server.pem   "-----BEGIN PRIVATE KEY----- $CANARY"
put certs/public.pem   "-----BEGIN CERTIFICATE----- public"
put deploy.key         "$CANARY"
put auth.json          "{\"github-oauth\": {\"github.com\": \"$CANARY\"}}"
put .netrc             "machine example.com login u password $CANARY"
put .git-credentials   "https://u:$CANARY@github.com"
put .npmrc             "//registry.npmjs.org/:_authToken=$CANARY"
put src/.npmrc         "//registry.npmjs.org/:_authToken=\${NPM_TOKEN}"
put .pypirc            "[pypi]
password = $CANARY"
put config/secrets.yml "secret: $CANARY"
put tools/.env/bin/activate "VIRTUAL_ENV=x"
put src/app.py         "print('hello')"
put docs/guide.md      "Set API_KEY in .env (see id_rsa docs)."
mkdir -p "$P/links" && ln -s ../.env "$P/links/link-to-env"
# rules.md: one added pattern, one exception, and an example region whose bullets must NOT count
cat > "$P/.claude/project/rules.md" <<'EOF'
# Rules

## Secret Files (optional)

- `config/secrets.yml` — the deploy secrets
- !`certs/public.pem` — a public certificate, no secret

```
- !*.pem
- !.env
```

## Deployment

- `docs/guide.md`
EOF
(cd "$P" && git init -q . && printf 'secret-ignored.txt\n' > .gitignore)

put .env.sample        "API_KEY="

# a project with no rules.md (not onboarded): the defaults still apply
Q="$ROOT/plain"
mkdir -p "$Q"
printf 'K=%s\n' "$CANARY" > "$Q/.env"

gitc() { git -c user.email=t@t -c user.name=t -c commit.gpgsign=false "$@"; }
# a git project with a TRACKED secret (committed, then changed), a path pattern in rules.md, and a CRAFT slice
# worktree outside the project root
G="$ROOT/gitproj"
mkdir -p "$G/config" "$G/src" "$G/.claude/project"
printf -- '-----BEGIN PRIVATE KEY----- %s\n' "$CANARY" > "$G/config/dev.pem"
printf 'deploy: %s\n' "$CANARY" > "$G/config/deploy-secrets.yml"
printf "print('hello')\n" > "$G/src/app.py"
printf 'K=%s\n' "$CANARY" > "$G/.env.test"   # tracked at the root, as Symfony does
printf '# Rules\n\n## Secret Files (optional)\n\n- `config/deploy-secrets.yml`\n' > "$G/.claude/project/rules.md"
printf '.env\n' > "$G/.gitignore"
(cd "$G" && git init -q . && gitc add -A && gitc commit -qm one \
  && printf 'more %s\n' "$CANARY" >> config/dev.pem && printf "print('x')\n" >> src/app.py \
  && gitc worktree add -q "$ROOT/gitproj-worktrees/slice-1" -b slice-1) >/dev/null 2>&1
WT="$ROOT/gitproj-worktrees/slice-1"

# a clean git project — the common case: its .env is ignored — plus an ignored build directory holding one
H="$ROOT/clean"
mkdir -p "$H/src" "$H/.next/standalone"
printf 'K=%s\n' "$CANARY" > "$H/.env"
printf 'K=%s\n' "$CANARY" > "$H/.next/standalone/.env.production"
printf "print('foo')\n" > "$H/src/app.py"
printf '.env\n.next/\n' > "$H/.gitignore"
(cd "$H" && git init -q . && gitc add -A && gitc commit -qm one) >/dev/null 2>&1

# a project whose rules.md excepts `id_rsa` and `~/.netrc`: neither may free a file outside the project
E="$ROOT/excproj"
mkdir -p "$E/.claude/project" "$E/keys" "$ROOT/outside" "$ROOT/home"
printf 'K %s\n' "$CANARY" > "$E/keys/id_rsa"
printf 'K %s\n' "$CANARY" > "$ROOT/outside/id_rsa"
printf 'machine x password %s\n' "$CANARY" > "$ROOT/home/.netrc"
printf '# Rules\n\n## Secret Files (optional)\n\n- !id_rsa\n- !~/.netrc\n' > "$E/.claude/project/rules.md"

# the hook without scripts/example-regions.sh next to it: exceptions are dropped, added patterns still count
mkdir -p "$ROOT/hookcopy/hooks" && cp "$HOOK" "$ROOT/hookcopy/hooks/"

# --- events -----------------------------------------------------------------------------------------------------
ev() { # <tool> <tool_input json> [cwd]
  python3 -c 'import json,sys; print(json.dumps({"session_id":"s","hook_event_name":"PreToolUse","tool_name":sys.argv[1],"tool_input":json.loads(sys.argv[2]),"cwd":sys.argv[3]}))' "$1" "$2" "${3:-$P}"
}
bash_ev() { # <command> [cwd]
  ev Bash "$(python3 -c 'import json,sys; print(json.dumps({"command": sys.argv[1]}))' "$1")" "${2:-$P}"
}
read_ev() { ev Read "{\"file_path\": \"$1\"}" "${2:-$P}"; }

OUT=""; ERRTXT=""; RC=0
HOOK_UT=""; HOOK_HOME=""   # set for one case: another copy of the hook / another HOME
run_hook() { # <shell> <stdin> [project] [PATH override]
  local errf="$ROOT/err" proj="${3:-$P}" hook="${HOOK_UT:-$HOOK}" home="${HOOK_HOME:-$HOME}"
  if [[ -n "${4:-}" ]]; then
    OUT="$(printf '%s' "$2" | (cd "$proj" && HOME="$home" PATH="$4" CLAUDE_PROJECT_DIR="$proj" "$1" "$hook" 2>"$errf"))"; RC=$?
  else
    OUT="$(printf '%s' "$2" | (cd "$proj" && HOME="$home" CLAUDE_PROJECT_DIR="$proj" "$1" "$hook" 2>"$errf"))"; RC=$?
  fi
  ERRTXT="$(cat "$errf" 2>/dev/null)"
}
verdict() { # the verdict of $OUT: allow (no output) | deny (a PreToolUse deny) | other
  [[ -z "$OUT" ]] && { echo allow; return; }
  printf '%s' "$OUT" | python3 -c '
import json, sys
try:
    d = json.loads(sys.stdin.read())["hookSpecificOutput"]
    ok = d["hookEventName"] == "PreToolUse" and d["permissionDecision"] == "deny" and d["permissionDecisionReason"].startswith("secrets guard: ")
    print("deny" if ok else "other")
except Exception:
    print("other")'
}
# case <label> <deny|allow> <event> [project] [PATH] [reason substring]
case_() {
  local label="$1" want="$2" input="$3" proj="${4:-$P}" path="${5:-}" sub="${6:-}" sh got
  for sh in "${LEGS[@]}"; do
    run_hook "$sh" "$input" "$proj" "$path"
    got="$(verdict)"
    if [[ "$RC" -ne 0 ]]; then bad "$label [$sh] — exit $RC"
    elif [[ "$OUT$ERRTXT" == *"$CANARY"* ]]; then bad "$label [$sh] — the canary leaked into the hook's output"
    elif [[ -n "$ERRTXT" ]]; then bad "$label [$sh] — text on stderr: $ERRTXT"
    elif [[ "$got" != "$want" ]]; then bad "$label [$sh] — got '$got', want '$want' ($OUT)"
    elif [[ -n "$sub" && "$OUT" != *"$sub"* ]]; then bad "$label [$sh] — the reason does not name '$sub': $OUT"
    else ok "$label [$sh]"; fi
  done
}

echo "== /bin/bash is the old bash this harness also runs under"
v="$("$OLD_BASH" -c 'printf %s "${BASH_VERSINFO[0]}"')"
[[ -n "$v" ]] && ok "/bin/bash runs (major version $v)" || bad "/bin/bash does not run"

echo "== Read"
case_ "Read .env"                          deny  "$(read_ev "$P/.env")" "" "" ".env is a secret file"
case_ "Read .env.local"                    deny  "$(read_ev "$P/.env.local")"
case_ "Read prod.env"                      deny  "$(read_ev "$P/prod.env")"
case_ "Read .envrc"                        deny  "$(read_ev "$P/.envrc")"
case_ "Read a relative .env"               deny  "$(read_ev ".env")"
case_ "Read config/id_rsa"                 deny  "$(read_ev "$P/config/id_rsa")"
case_ "Read ~-style ssh key"               deny  "$(read_ev "$P/home/.ssh/id_ed25519")"
case_ "Read certs/server.pem"              deny  "$(read_ev "$P/certs/server.pem")"
case_ "Read deploy.key"                    deny  "$(read_ev "$P/deploy.key")"
case_ "Read auth.json"                     deny  "$(read_ev "$P/auth.json")"
case_ "Read .netrc"                        deny  "$(read_ev "$P/.netrc")"
case_ "Read .git-credentials"              deny  "$(read_ev "$P/.git-credentials")"
case_ "Read .npmrc holding a token"        deny  "$(read_ev "$P/.npmrc")" "" "" "holding a token"
case_ "Read .pypirc holding a password"    deny  "$(read_ev "$P/.pypirc")"
case_ "Read a symlink to .env"             deny  "$(read_ev "$P/links/link-to-env")"
case_ "Read config/secrets.yml (rules.md adds it)" deny "$(read_ev "$P/config/secrets.yml")"
case_ "Read .env.example (exception)"      allow "$(read_ev "$P/.env.example")"
case_ "Read .env.dist (exception)"         allow "$(read_ev "$P/.env.dist")"
case_ "Read id_rsa.pub"                    allow "$(read_ev "$P/config/id_rsa.pub")"
case_ "Read certs/public.pem (rules.md excepts it)" allow "$(read_ev "$P/certs/public.pem")"
case_ "Read .npmrc with a \${VAR} reference" allow "$(read_ev "$P/src/.npmrc")"
case_ "Read a file inside a .env/ directory (virtualenv)" allow "$(read_ev "$P/tools/.env/bin/activate")"
case_ "Read src/app.py"                    allow "$(read_ev "$P/src/app.py")"
case_ "Read .env in a project with no rules.md" deny "$(read_ev "$Q/.env" "$Q")" "$Q"

echo "== Grep"
case_ "Grep over the project (unignored .env)"   deny  "$(ev Grep '{"pattern":"KEY"}')" "" "" "this Grep would search"
case_ "Grep path = .env"                         deny  "$(ev Grep "{\"pattern\":\"KEY\",\"path\":\"$P/.env\"}")"
case_ "Grep path = src/"                         allow "$(ev Grep "{\"pattern\":\"KEY\",\"path\":\"$P/src\"}")"
case_ "Grep with glob *.py"                      allow "$(ev Grep '{"pattern":"KEY","glob":"*.py"}')"
case_ "Grep with glob .env*"                     deny  "$(ev Grep '{"pattern":"KEY","glob":".env*"}')"
case_ "Grep with glob *.{pem,key}"               deny  "$(ev Grep '{"pattern":"KEY","glob":"*.{pem,key}"}')"
case_ "Grep over links/ (a symlink to .env — judged by its target)" deny "$(ev Grep "{\"pattern\":\"KEY\",\"path\":\"$P/links\"}")"
case_ "Grep over docs/ (no secrets)"             allow "$(ev Grep "{\"pattern\":\"KEY\",\"path\":\"$P/docs\"}")"

echo "== Glob (paths only, never content)"
case_ "Glob **/.env*"                            allow "$(ev Glob '{"pattern":"**/.env*"}')"

echo "== Bash stage 1 — a word names a secret file"
case_ "cat .env"                                  deny  "$(bash_ev 'cat .env')"
case_ "cd config && cat id_rsa"                   deny  "$(bash_ev 'cd config && cat id_rsa')"
case_ "cp config/id_rsa /tmp/x"                   deny  "$(bash_ev 'cp config/id_rsa /tmp/x')"
case_ "source .env.local"                         deny  "$(bash_ev 'source .env.local')"
case_ ". .env"                                    deny  "$(bash_ev '. .env')"
case_ "cat certs/* (glob expands to a secret)"    deny  "$(bash_ev 'cat certs/*')"
case_ "F=.env; cat \$F"                           deny  "$(bash_ev 'F=.env; cat $F')"
case_ "head -1 < .env"                            deny  "$(bash_ev 'head -1 < .env')"
case_ "echo \"\$(cat .env)\""                     deny  "$(bash_ev 'echo "$(cat .env)"')"
case_ "backticks: echo \`cat .env\`"              deny  "$(bash_ev 'echo `cat .env`')"
case_ "bash -c 'head -1 certs/server.pem'"        deny  "$(bash_ev "bash -c 'head -1 certs/server.pem'")"
case_ "docker run --env-file=.env"                deny  "$(bash_ev 'docker run --env-file=.env img')"
case_ "cat \$HOME-style absolute key path"        deny  "$(bash_ev "cat $P/home/.ssh/id_ed25519")"
case_ "cat links/link-to-env (symlink)"           deny  "$(bash_ev 'cat links/link-to-env')"
case_ "unquoted heredoc expanding \$(cat .env)"   deny  "$(bash_ev 'cat <<EOF
key: $(cat .env)
EOF')"
case_ "cat .env.example"                          allow "$(bash_ev 'cat .env.example')"
case_ "cp .env.example .env (secret only as destination)" allow "$(bash_ev 'cp .env.example .env')"
case_ "echo X=1 >> .env (write target)"           allow "$(bash_ev 'echo X=1 >> .env')"
case_ "ls -la .env && test -f .env (metadata)"    allow "$(bash_ev 'ls -la .env && test -f .env')"
case_ "git check-ignore .env"                     allow "$(bash_ev 'git check-ignore .env')"
case_ "grep id_rsa docs/guide.md (a word, no such file)" allow "$(bash_ev 'grep id_rsa docs/guide.md')"
case_ "commit message heredoc naming .env"        allow "$(bash_ev "git commit -m \"\$(cat <<'EOF'
block cat .env reads
EOF
)\"")"
case_ "grep --exclude=.env* (a pattern, not a file)" allow "$(bash_ev 'grep -n KEY --exclude=.env* src/app.py')"
case_ "python3 src/app.py"                        allow "$(bash_ev 'python3 src/app.py')"

echo "== Bash stage 2 — environment dumps"
case_ "env"                                       deny  "$(bash_ev 'env')" "" "" "prints the environment"
case_ "env | sort"                                deny  "$(bash_ev 'env | sort')"
case_ "printenv"                                  deny  "$(bash_ev 'printenv')"
case_ "set"                                       deny  "$(bash_ev 'set')"
case_ "export -p"                                 deny  "$(bash_ev 'export -p')"
case_ "declare -p"                                deny  "$(bash_ev 'declare -p')"
case_ "docker compose config"                     deny  "$(bash_ev 'docker compose config')"
case_ "docker compose -f x.yml config"            deny  "$(bash_ev 'docker compose -f x.yml config')"
case_ "docker-compose config"                     deny  "$(bash_ev 'docker-compose config')"
case_ "env FOO=1 python3 src/app.py"              allow "$(bash_ev 'env FOO=1 python3 src/app.py')"
case_ "printenv PATH"                             allow "$(bash_ev 'printenv PATH')"
case_ "set -euo pipefail"                         allow "$(bash_ev 'set -euo pipefail')"
case_ "export FOO=1"                              allow "$(bash_ev 'export FOO=1')"

echo "== Bash stage 3 — recursive reads over a tree holding a secret"
case_ "grep -rn KEY ."                            deny  "$(bash_ev 'grep -rn KEY .')" "" "" "recursive grep"
case_ "grep -R KEY (no path = cwd)"               deny  "$(bash_ev 'grep -R KEY')"
case_ "grep --recursive KEY config"               deny  "$(bash_ev 'grep --recursive KEY config')"
case_ "find . -type f -exec cat {} +"             deny  "$(bash_ev 'find . -type f -exec cat {} +')"
case_ "find . | xargs cat"                        deny  "$(bash_ev 'find . -type f | xargs cat')"
case_ "grep -rn KEY src"                          allow "$(bash_ev 'grep -rn KEY src')"
case_ "grep -rn --include=*.py KEY ."             allow "$(bash_ev 'grep -rn --include=*.py KEY .')"
case_ "find . -name '*.py' -exec cat {} +"        allow "$(bash_ev "find . -name '*.py' -exec cat {} +")"
case_ "find . -name '*.pem' -exec ls {} +"        allow "$(bash_ev "find . -name '*.pem' -exec ls {} +")"
case_ "grep -rn KEY docs"                         allow "$(bash_ev 'grep -rn KEY docs')"

echo "== Bash — rg, brace expansion, unknown prefixes, interpreter code, nesting (review round 1)"
case_ "rg KEY (an unignored .env in the tree)"    deny  "$(bash_ev 'rg KEY')" "" "" "this rg would search"
case_ "rg KEY src"                                allow "$(bash_ev 'rg KEY src')"
case_ "rg -n KEY .env"                            deny  "$(bash_ev 'rg -n KEY .env')"
case_ "cat .{env,x} (brace expansion)"            deny  "$(bash_ev 'cat .{env,x}')"
case_ "diff .env{,.example}"                      deny  "$(bash_ev 'diff .env{,.example}')"
case_ "cd \"\$(git rev-parse --show-toplevel)\" && cat .env (from src/)" deny "$(bash_ev 'cd "$(git rev-parse --show-toplevel)" && cat .env' "$P/src")"
case_ "cat \$(git rev-parse --show-toplevel)/.env (from src/)" deny "$(bash_ev 'cat $(git rev-parse --show-toplevel)/.env' "$P/src")"
case_ "python3 -c \"open('.env')\""               deny  "$(bash_ev "python3 -c \"print(open('.env').read())\"")" "" "" "program's code"
case_ "node -e \"readFileSync('.env')\""          deny  "$(bash_ev "node -e \"console.log(require('fs').readFileSync('.env','utf8'))\"")"
case_ "a heredoc fed to python3 opening .env"     deny  "$(bash_ev "python3 - <<'EOF'
print(open('.env').read())
EOF")"
case_ "a heredoc fed to bash: cat .env"           deny  "$(bash_ev "bash <<'EOF'
cat .env
EOF")"
case_ "python3 -c \"print(1)\""                   allow "$(bash_ev 'python3 -c "print(1)"')"
D3="$(python3 -c 'import shlex; c="ls"
for _ in range(3): c="sh -c "+shlex.quote(c)
print(c)')"
D4="$(python3 -c 'import shlex; c="ls"
for _ in range(4): c="sh -c "+shlex.quote(c)
print(c)')"
case_ "three nested sh -c"                        allow "$(bash_ev "$D3")"
case_ "four nested sh -c (too deep to judge)"     deny  "$(bash_ev "$D4")" "" "" "too deeply"
case_ "ps eww (environments)"                     deny  "$(bash_ev 'ps eww')" "" "" "environments"
case_ "cat /proc/self/environ"                    deny  "$(bash_ev 'cat /proc/self/environ')"
case_ "ps aux"                                    allow "$(bash_ev 'ps aux')"
case_ "echo \".env\" >> .gitignore (a printed word)" allow "$(bash_ev 'echo ".env" >> .gitignore')"
case_ "cat \"\$(pwd)\"/.env (a quoted unknown prefix)" deny "$(bash_ev 'cat "$(pwd)"/.env')"
case_ "D=\$(pwd); cat \"\$D\"/.env"              deny  "$(bash_ev 'D=$(pwd); cat "$D"/.env')"
case_ "cat \"\${D:-.}/.env\""                     deny  "$(bash_ev 'cat "${D:-.}/.env"')"
case_ "mkdir -p b && cd b && cat ../.env (a cd into a new directory)" deny "$(bash_ev 'mkdir -p b && cd b && cat ../.env')"
case_ "cp .env.example \"\$T/.env\" (a cp destination)" allow "$(bash_ev 'T=$(mktemp -d) && cp .env.example "$T/.env"')"
case_ "echo \"\$(pwd)/.env\" (a printed word)"      allow "$(bash_ev 'echo "$(pwd)/.env"')"
case_ "test -f \"\$DIR/.env\" (metadata)"          allow "$(bash_ev 'test -f "$DIR/.env"')"
case_ "ps -o pid,user,command -p 1"               allow "$(bash_ev 'ps -o pid,user,command -p 1')"
case_ "ps -eo pid,etime,comm"                     allow "$(bash_ev 'ps -eo pid,etime,comm')"
case_ "cat <<'EOF' | bash (a heredoc piped into a shell)" deny "$(bash_ev "cat <<'EOF' | bash
cat .env
EOF")"
case_ "bash <<< \"cat .env\" (a here-string to a shell)" deny "$(bash_ev 'bash <<< "cat .env"')"
case_ "grep -n .env .gitignore (the pattern is no file)" allow "$(bash_ev 'grep -n .env .gitignore')"

echo "== git commands over a tracked secret (gitproj: config/dev.pem is tracked and changed)"
case_ "git diff"                                  deny  "$(bash_ev 'git diff' "$G")" "$G" "" "git diff"
case_ "git diff -- src/app.py"                    allow "$(bash_ev 'git diff -- src/app.py' "$G")" "$G"
case_ "git diff -- . ':!config/dev.pem'"          allow "$(bash_ev "git diff -- . ':!config/dev.pem'" "$G")" "$G"
case_ "git diff --stat"                           allow "$(bash_ev 'git diff --stat' "$G")" "$G"
case_ "git show HEAD"                             deny  "$(bash_ev 'git show HEAD' "$G")" "$G"
case_ "git log -p -1"                             deny  "$(bash_ev 'git log -p -1' "$G")" "$G"
case_ "git log --oneline"                         allow "$(bash_ev 'git log --oneline' "$G")" "$G"
case_ "git grep -n BEGIN"                         deny  "$(bash_ev 'git grep -n BEGIN' "$G")" "$G"
case_ "git grep -n hello -- src"                  allow "$(bash_ev 'git grep -n hello -- src' "$G")" "$G"
case_ "git show HEAD:config/dev.pem"              deny  "$(bash_ev 'git show HEAD:config/dev.pem' "$G")" "$G"
case_ "git cat-file -p HEAD:config/dev.pem"       deny  "$(bash_ev 'git cat-file -p HEAD:config/dev.pem' "$G")" "$G"
case_ "git status"                                allow "$(bash_ev 'git status' "$G")" "$G"
# review round 2: the probe never runs a program or writes a file the command names (R2-1) …
no_mark() { # <label> <marker>
  [[ ! -e "$2" ]] && ok "$1 — the guard ran nothing (no marker)" || bad "$1 — the guard itself ran the command's program"
}
case_ "git grep -nO'touch …' (a pager in a short cluster)" deny "$(bash_ev "git grep -nO'touch $ROOT/mark1' print" "$G")" "$G" "" "write a file or run a program"
no_mark "git grep -nO" "$ROOT/mark1"
case_ "git grep --open-files-in-pag=… (an abbreviation)" deny "$(bash_ev "git grep --open-files-in-pag='touch $ROOT/mark2' print" "$G")" "$G"
no_mark "git grep --open-files-in-pag" "$ROOT/mark2"
case_ "git log --output=… -p"                     deny  "$(bash_ev "git log --output=$ROOT/mark3 -p -1" "$G")" "$G"
no_mark "git log --output" "$ROOT/mark3"
case_ "git grep --open-f=… (a shorter abbreviation)" deny "$(bash_ev "git grep --open-f='touch $ROOT/mark4' print" "$G")" "$G"
no_mark "git grep --open-f" "$ROOT/mark4"
# positive control: run directly, the marker commands above DO run a program (else the no-marker checks prove nothing)
(cd "$G" && git grep -nO"touch $ROOT/mark0" print >/dev/null 2>&1)
[[ -e "$ROOT/mark0" ]] && ok "positive control: git grep -nO'touch …' run directly creates its marker" || bad "positive control: the marker command does not run a program"
# review round 3
case_ "git grep -n K HEAD (a root .env.test, printed as HEAD:.env.test)" deny "$(bash_ev 'git grep -n K HEAD' "$G")" "$G"
case_ "git grep -n hello HEAD -- src"             allow "$(bash_ev 'git grep -n hello HEAD -- src' "$G")" "$G"
case_ "git log --dd -1 (implies a patch)"         deny  "$(bash_ev 'git log --dd -1' "$G")" "$G"
case_ "git log -p -SFOO -- src (an attached value, no -O)" allow "$(bash_ev 'git log -p -SFOO -- src' "$G")" "$G"
case_ "git show HEAD -- src ':!src/x.py' (a magic pathspec)" allow "$(bash_ev "git show HEAD -- src ':!src/x.py'" "$G")" "$G"
case_ "git --exec-path=… diff"                    deny  "$(bash_ev "git --exec-path=$ROOT diff" "$G")" "$G"
# … and reads exit 1 / blobs / implied patches right
case_ "git diff --quiet"                          allow "$(bash_ev 'git diff --quiet' "$G")" "$G"
case_ "git diff --exit-code -- src/app.py"        allow "$(bash_ev 'git diff --exit-code -- src/app.py' "$G")" "$G"
case_ "git show HEAD:.gitignore (a blob that names .env)" allow "$(bash_ev 'git show HEAD:.gitignore' "$G")" "$G"
case_ "git log --binary -1 (implies a patch)"     deny  "$(bash_ev 'git log --binary -1' "$G")" "$G"

echo "== worktrees and the scope of exceptions"
case_ "Read config/deploy-secrets.yml in the project (rules.md path pattern)" deny "$(read_ev "$G/config/deploy-secrets.yml" "$G")" "$G"
case_ "Read config/deploy-secrets.yml in a slice worktree outside the project" deny "$(read_ev "$WT/config/deploy-secrets.yml" "$WT")" "$G"
case_ "Read keys/id_rsa (rules.md: - !id_rsa)"    allow "$(read_ev "$E/keys/id_rsa" "$E")" "$E"
case_ "Read an id_rsa outside the project (- !id_rsa does not reach it)" deny "$(read_ev "$ROOT/outside/id_rsa" "$E")" "$E"
HOOK_HOME="$ROOT/home"
case_ "Read ~/.netrc (rules.md: - !~/.netrc is ignored)" deny "$(read_ev "$ROOT/home/.netrc" "$E")" "$E"
HOOK_HOME=""

echo "== the common case: a project whose .env is ignored (clean)"
case_ "Grep over the project"                     allow "$(ev Grep '{"pattern":"foo"}' "$H")" "$H"
case_ "Grep with glob .env*"                      deny  "$(ev Grep '{"pattern":"K","glob":".env*"}' "$H")" "$H"
case_ "Grep path = .next/standalone (inside an ignored directory)" deny "$(ev Grep "{\"pattern\":\"K\",\"path\":\"$H/.next/standalone\"}" "$H")" "$H" "" "ignored directory"
case_ "rg foo"                                    allow "$(bash_ev 'rg foo' "$H")" "$H"
case_ "rg -uu foo"                                deny  "$(bash_ev 'rg -uu foo' "$H")" "$H"
case_ "rg -g '.env*' K"                           deny  "$(bash_ev "rg -g '.env*' K" "$H")" "$H"
case_ "rg K .next"                                deny  "$(bash_ev 'rg K .next' "$H")" "$H"
case_ "rg --files"                                allow "$(bash_ev 'rg --files' "$H")" "$H"
case_ "git ls-files | xargs grep -n foo"          allow "$(bash_ev 'git ls-files | xargs grep -n foo' "$H")" "$H"
case_ "find . -name '*.py' | xargs grep -n foo"   allow "$(bash_ev "find . -name '*.py' | xargs grep -n foo" "$H")" "$H"
case_ "grep -rn --exclude=.env --exclude-dir=.next foo ." allow "$(bash_ev 'grep -rn --exclude=.env --exclude-dir=.next foo .' "$H")" "$H"
case_ "Grep type py over a tree with an unignored .env" allow "$(ev Grep '{"pattern":"KEY","type":"py"}')"
case_ "Grep type yaml (rules.md's config/secrets.yml)" deny "$(ev Grep '{"pattern":"KEY","type":"yaml"}')"
case_ "Read .env.sample (exception)"              allow "$(read_ev "$P/.env.sample")"

echo "== MCP tools"
CTX=mcp__plugin_context-mode_context-mode__ctx_execute
case_ "ctx_execute shell: grep -rn KEY ."         deny  "$(ev "$CTX" '{"language":"shell","code":"grep -rn KEY ."}')" "" "" "recursive grep"
case_ "ctx_execute python: open('.env')"          deny  "$(ev "$CTX" '{"language":"python","code":"print(open(\".env\").read())"}')"
case_ "ctx_execute python: print(1)"              allow "$(ev "$CTX" '{"language":"python","code":"print(1)"}')"
case_ "ctx_execute javascript: a template literal \`.env\`" deny "$(ev "$CTX" '{"language":"javascript","code":"console.log(require(\"fs\").readFileSync(`.env`, \"utf8\"))"}')"
case_ "ctx_execute javascript: \`\${root}/.env\`"    deny  "$(ev "$CTX" '{"language":"javascript","code":"const root = process.cwd(); require(\"fs\").readFileSync(`${root}/.env`)"}')"
case_ "ctx_execute with file = .env"              deny  "$(ev "$CTX" '{"language":"shell","code":"wc -l $CTX_FILE","file":".env"}')"
case_ "ctx_batch_execute commands[].command = cat .env" deny "$(ev mcp__plugin_context-mode_context-mode__ctx_batch_execute '{"commands":[{"label":"a","command":"cat .env"}],"queries":["x"]}')"
case_ "an MCP read_file of src/app.py"            allow "$(ev mcp__ide__read_file '{"path":"src/app.py"}')"
case_ "an MCP read_file of .env"                  deny  "$(ev mcp__ide__read_file '{"file_path":".env"}')"
case_ "an MCP tool whose free text names .env"    allow "$(ev mcp__notes__search '{"query":"cat .env"}')"

echo "== without example-regions.sh: exceptions dropped, added patterns kept"
HOOK_UT="$ROOT/hookcopy/hooks/secrets-guard.sh"
case_ "Read certs/public.pem (its exception is dropped)" deny "$(read_ev "$P/certs/public.pem")"
case_ "Read config/secrets.yml (the added pattern still counts)" deny "$(read_ev "$P/config/secrets.yml")"
HOOK_UT=""

echo "== fail-closed"
case_ "malformed event JSON"                      deny  "this is not json" "" "" "could not be parsed"
case_ "event JSON that is not an object"          deny  '["Read"]'
NOPY="$ROOT/nopy"; mkdir -p "$NOPY"
for t in cat dirname; do ln -s "$(command -v "$t")" "$NOPY/$t"; done
case_ "no python3 on PATH"                        deny  "$(read_ev "$P/src/app.py")" "" "$NOPY" "xcode-select --install"
BADPY="$ROOT/badpy"; mkdir -p "$BADPY"
for t in cat dirname; do ln -s "$(command -v "$t")" "$BADPY/$t"; done
printf '#!/bin/sh\nexit 1\n' > "$BADPY/python3"; chmod +x "$BADPY/python3"
case_ "a python3 that does not run (macOS stub)"  deny  "$(read_ev "$P/src/app.py")" "" "$BADPY" "python3 is missing or does not run"
case_ "a tool the guard does not judge (Write)"   allow "$(ev Write "{\"file_path\":\"$P/.env\",\"content\":\"x\"}")"

# --- pins -------------------------------------------------------------------------------------------------------
# pin_hooks <hooks.json> → one line per violation, nothing when it holds
pin_hooks() {
  python3 - "$1" <<'PY'
import json, sys
want = 'bash "${CLAUDE_PLUGIN_ROOT}/hooks/secrets-guard.sh"'
try:
    d = json.load(open(sys.argv[1]))
except Exception as e:
    print("unparseable"); sys.exit(0)
groups = [g for g in d.get("hooks", {}).get("PreToolUse", []) for h in g.get("hooks", []) if h.get("command") == want]
if len(groups) != 1:
    print("secrets-guard.sh registered %d times under PreToolUse (want 1)" % len(groups)); sys.exit(0)
g = groups[0]
if len(g.get("hooks", [])) != 1:
    print("secrets-guard.sh shares its matcher group with another hook")
want_m = "^(Read|Grep|Bash|mcp__.*)$"   # anchored regex: the three tools and every MCP tool, not Glob
if g.get("matcher") != want_m:
    print("matcher is %r, want %r" % (g.get("matcher"), want_m))
h = g["hooks"][0]
if h.get("onFailure") != "block":
    print('no "onFailure": "block"')
if h.get("type") != "command":
    print("not a command hook")
PY
}
# pin_defaults <hook> → the header's default lists equal the hook's own (--defaults), both directions
pin_defaults() {
  python3 - "$1" <<'PY'
import re, subprocess, sys
f = sys.argv[1]
src = open(f).read()
out = subprocess.run(["bash", f, "--defaults"], capture_output=True, text=True).stdout
got = {k: [l.split("=", 1)[1] for l in out.splitlines() if l.startswith(k + "=")] for k in ("SECRET", "EXCEPT", "CONTENT")}
hdr = src.split("# WHAT IS DENIED")[0]
def block(start, stop):
    m = re.search(r"#   " + start + r"\s+(.*?)\n#   " + stop, hdr, re.S)
    if not m:
        return None
    return [w for w in re.sub(r"\n#\s*", " ", m.group(1)).split() if w and w[0] not in "—("]
sec = block("default secret patterns", "default exceptions")
exc = block("default exceptions", "by content")
con = re.search(r"#   by content\s+(\S+)\s+(\S+)\s+—", hdr)
if sec != got["SECRET"]:
    print("header secret patterns %s != hook %s" % (sec, got["SECRET"]))
if exc != got["EXCEPT"]:
    print("header exceptions %s != hook %s" % (exc, got["EXCEPT"]))
if not con or [con.group(1), con.group(2)] != got["CONTENT"]:
    print("header content files != hook %s" % got["CONTENT"])
PY
}
# pin_rule <repo-root> → the marked rule sentence: one canonical line in the baseline, one equal copy in each agent,
# no marker anywhere else
pin_rule() {
  python3 - "$1" <<'PY'
import os, re, sys
root = sys.argv[1]
MARK = re.compile(r"\s*<!-- craft:secrets-rule( canonical)? -->\s*$")
base = os.path.join(root, "skills/senior-developer/SKILL.md")
agents = sorted(os.path.join(root, "agents", f) for f in os.listdir(os.path.join(root, "agents")) if f.endswith(".md"))
def marked(f):
    out = []
    for ln in open(f, encoding="utf-8"):
        if "craft:secrets-rule" in ln:
            m = MARK.search(ln)
            out.append((bool(m and m.group(1)), MARK.sub("", ln.rstrip("\n")) if m else None))
    return out
canon = marked(base)
if len(canon) != 1 or not canon[0][0] or canon[0][1] is None:
    print("the baseline has %d marked lines, want exactly one canonical" % len(canon)); sys.exit(0)
text = canon[0][1]
if "secrets-guard.sh" not in text or "ask the human" not in text:
    print("the canonical sentence lost its content")
for a in agents:
    m = marked(a)
    rel = os.path.relpath(a, root)
    if len(m) != 1:
        print("%s has %d marked lines, want 1" % (rel, len(m)))
    elif m[0][0]:
        print("%s carries the canonical marker" % rel)
    elif m[0][1] != text:
        print("%s: the copy differs from the baseline" % rel)
allowed = {os.path.realpath(base)} | {os.path.realpath(a) for a in agents}
for d, dirs, files in os.walk(root):
    dirs[:] = [x for x in dirs if x not in (".git", "node_modules") and not x.startswith(".closed")]
    for fn in files:
        if not fn.endswith(".md"):
            continue
        p = os.path.join(d, fn)
        if os.path.realpath(p) in allowed or "/.claude/plans/" in p or "/.claude/project/" in p:
            continue
        try:
            if any(MARK.search(l) for l in open(p, encoding="utf-8", errors="replace")):
                print("an unbound marked line in " + os.path.relpath(p, root))
        except Exception:
            pass
PY
}

# pin_pointer <file> → the default list is not copied there: the file points to `secrets-guard.sh --defaults`
# instead and names its examples as examples (review round 1, R1-15 — an unbound copy is the violation)
pin_pointer() {
  python3 - "$1" <<'PY'
import sys
s = open(sys.argv[1], encoding="utf-8").read()
if "secrets-guard.sh --defaults" not in s:
    print(sys.argv[1] + " does not point to `secrets-guard.sh --defaults`")
for full in ("id_ecdsa_sk", "_netrc", "*.pfx", ".envrc"):
    if full in s:
        print(sys.argv[1] + " copies the default list (" + full + ")")
PY
}

echo "== pins (positive control: the unchanged tree)"
v="$(pin_hooks "$HOOKS_JSON")";   [[ -z "$v" ]] && ok "hooks.json: one own PreToolUse entry, ^(Read|Grep|Bash|mcp__.*)$, onFailure block, quoted command" || bad "hooks.json: $v"
for f in templates/rules.md.template docs/index.html; do
  v="$(pin_pointer "$REPO_ROOT/$f")"; [[ -z "$v" ]] && ok "$f points to --defaults, copies no default list" || bad "$v"
done
v="$(pin_defaults "$HOOK")";      [[ -z "$v" ]] && ok "the hook header's default lists equal the hook's own (--defaults)" || bad "defaults: $v"
v="$(pin_rule "$REPO_ROOT")";     [[ -z "$v" ]] && ok "the rule sentence: canonical in the baseline, an equal copy in each agents/*.md, nowhere else" || bad "rule: $v"

echo "== mutated copies must go red"
MUT="$ROOT/mut"
red() { # <label> <pin output>
  [[ -n "$2" ]] && ok "self-test '$1' — correctly RED" || bad "self-test '$1' stayed green"
}
mut_json() { # <label> <python statement on d>
  mkdir -p "$MUT"; python3 - "$HOOKS_JSON" "$MUT/hooks.json" "$2" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
g = [g for g in d["hooks"]["PreToolUse"] if any("secrets-guard" in h.get("command", "") for h in g["hooks"])][0]
exec(sys.argv[3])
json.dump(d, open(sys.argv[2], "w"))
PY
  red "$1" "$(pin_hooks "$MUT/hooks.json")"
}
mut_json "no onFailure"            'del g["hooks"][0]["onFailure"]'
mut_json "onFailure: allow"        'g["hooks"][0]["onFailure"] = "allow"'
mut_json "matcher without Bash"    'g["matcher"] = "^(Read|Grep|mcp__.*)$"'
mut_json "matcher without MCP"     'g["matcher"] = "Read|Grep|Bash"'
mut_json "matcher unanchored"      'g["matcher"] = "Read|Grep|Bash|mcp__.*"'
mut_json "unquoted command"        'g["hooks"][0]["command"] = "bash ${CLAUDE_PLUGIN_ROOT}/hooks/secrets-guard.sh"'
mut_json "shared matcher group"    'g["hooks"].append({"type": "command", "command": "bash x.sh"})'
mut_json "registered twice"        'd["hooks"]["PreToolUse"].append(json.loads(json.dumps(g)))'

mkdir -p "$MUT/hooks" "$MUT/scripts"
cp "$REPO_ROOT/scripts/example-regions.sh" "$MUT/scripts/"
sed 's/"auth.json", ".netrc"/".netrc"/' "$HOOK" > "$MUT/hooks/secrets-guard.sh"
red "a default dropped from the hook, not the header" "$(pin_defaults "$MUT/hooks/secrets-guard.sh")"
sed 's/^#   default exceptions       .env.example  .env.dist  .env.sample/#   default exceptions       .env.example  .env.dist/' "$HOOK" > "$MUT/hooks/secrets-guard.sh"
red "an exception dropped from the header, not the hook" "$(pin_defaults "$MUT/hooks/secrets-guard.sh")"

printf '%s\n' '> the full list: `bash <plugin-root>/hooks/secrets-guard.sh --defaults`' '> `.env*`, `id_ecdsa_sk`, `_netrc`' > "$MUT/tpl.md"
red "a template that copies the default list" "$(pin_pointer "$MUT/tpl.md")"
printf '%s\n' '> defaults e.g. `.env*`' > "$MUT/tpl.md"
red "a template without the --defaults pointer" "$(pin_pointer "$MUT/tpl.md")"

mk_tree() { rm -rf "$MUT/tree"; mkdir -p "$MUT/tree/skills/senior-developer" "$MUT/tree/agents"; cp "$BASELINE" "$MUT/tree/skills/senior-developer/"; cp "$REPO_ROOT"/agents/*.md "$MUT/tree/agents/"; }
mk_tree; sed -i.bak 's/ask the human\. <!-- craft:secrets-rule -->/ask someone. <!-- craft:secrets-rule -->/' "$MUT/tree/agents/slice-builder.md"
red "an agent's copy reworded" "$(pin_rule "$MUT/tree")"
mk_tree; sed -i.bak 's/ <!-- craft:secrets-rule -->//' "$MUT/tree/agents/code-reviewer.md"
red "an agent's marker removed" "$(pin_rule "$MUT/tree")"
mk_tree; sed -i.bak 's/<!-- craft:secrets-rule canonical -->/<!-- craft:secrets-rule -->/' "$MUT/tree/skills/senior-developer/SKILL.md"
red "the canonical marker turned plain" "$(pin_rule "$MUT/tree")"
mk_tree; printf -- '- x <!-- craft:secrets-rule -->\n' > "$MUT/tree/agents/new-agent.md"
red "a new agent with a different sentence" "$(pin_rule "$MUT/tree")"
mk_tree; mkdir -p "$MUT/tree/commands"; grep 'craft:secrets-rule' "$MUT/tree/agents/plan-architect.md" > "$MUT/tree/commands/x.md"
red "a marked copy outside the bound sites" "$(pin_rule "$MUT/tree")"
mk_tree; printf -- '- an agent without the rule\n' > "$MUT/tree/agents/new-agent.md"
red "a new agent without the rule" "$(pin_rule "$MUT/tree")"

echo
echo "RESULT: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
