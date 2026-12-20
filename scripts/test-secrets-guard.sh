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
# (stdout, stderr) — the saved agent-browser sessions under a fixture HOME (slice-115) too. Every case runs twice — under the bash this harness runs in and under /bin/bash (3.2 on macOS) —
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
# the OS UI language the hook falls back to for the dev-access prompt (test seam): fixed, so no case depends on the
# machine; the language cases below set it, a clean HOME and the profile / settings themselves
export CRAFT_SECRETS_GUARD_OS_LANG=en_US.UTF-8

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

# a project with dev access (F14, slice-107): rules.md declares dev files and Production-Hosts; .craft/ is ignored.
# Every dev file carries the canary in a value: the hook must answer `ask` or `deny`, never print it.
D="$ROOT/devproj"
mkdir -p "$D/.craft" "$D/config" "$D/.claude/project"
devf() { # <path> <header line or -> [extra line]
  { [[ "$2" != "-" ]] && printf '%s\n' "$2"
    printf 'ADMIN_USER=admin\nADMIN_PASS=%s\nBASE_URL=https://staging.example.test/login\nAPI_HOST=localhost:8000\n' "$CANARY"
    [[ -n "${3:-}" ]] && printf '%s\n' "$3"; } > "$D/$1"
}
DEVH='# craft:dev-access environment=staging hosts=staging.example.test,localhost:8000'
devf .craft/dev-access.env "$DEVH"
devf .craft/dev-noheader.env -
devf .craft/dev-prod.env '# craft:dev-access environment=production hosts=staging.example.test,localhost:8000'
devf .craft/dev-prodhost.env '# craft:dev-access environment=staging hosts=staging.example.test,localhost:8000,app.example.com'
devf .craft/dev-outside.env "$DEVH" 'REPORT_URL=https://app.example.com/report'
devf .craft/dev-foreign.env "$DEVH" 'MAIL_HOST=smtp.other.test'
devf .craft/dev-garbage.env "$DEVH" 'this is no key value line'
devf .craft/undeclared.env "$DEVH"
devf .craft/dev-remember.env "$DEVH remember=always"
devf .craft/dev-badremember.env "$DEVH remember=sometimes"
devf .craft/dev-pghost.env "$DEVH" 'PGHOST=db.prod.example.com'
devf .craft/dev-server.env "$DEVH" 'DB_SERVER=db.other.test'
devf .craft/dev-servers.env "$DEVH" 'KAFKA_SERVERS=staging.example.test:9092,db.other.test:9092'
devf .craft/dev-schemerel.env "$DEVH" 'API_BASE=//db.other.test/v1'
devf .craft/dev-multihost.env "$DEVH" 'MONGO_URL=mongodb://u:x@staging.example.test:27017,db.other.test:27017/app'
devf .craft/dev-userinfo.env "$DEVH" 'HOOK_URL=https://staging.example.test@db.other.test/'
devf .craft/dev-backslash.env "$DEVH" 'HOOK_URL=https://db.other.test\@staging.example.test/'
devf .craft/dev-upper.env "$DEVH" 'HOOK_URL=https://DB.OTHER.TEST/'
devf .craft/dev-upperok.env "$DEVH" 'HOOK_URL=https://STAGING.Example.Test/x//y'
devf .craft/dev-port.env "$DEVH" 'HOOK_URL=http://localhost:9000/'
devf .craft/dev-anyport.env "$DEVH" 'HOOK_URL=https://staging.example.test:8443/'
devf .craft/dev-dollar.env "$DEVH" 'REPORT_HOST=${PROD_HOST}'
devf .craft/dev-trailingdot.env "$DEVH,app.example.com."
devf .craft/dev-urlprod.env "$DEVH,api.example.com"
devf .craft/dev-ipv6.env "$DEVH,[2001:db8::1]:443"
mkdir -p "$D/.craft/real"; devf .craft/real/dev.env "$DEVH"; ln -s real "$D/.craft/sub"
printf 'x\n' > "$D/See"
devf devcreds "$DEVH"
devf .craft/dev-comment.env "$DEVH" '# DB_HOST=db.prod.example.com'
devf .craft/dev-commenturl.env "$DEVH" '#   old: https://app.example.com/admin'
devf .craft/dev-commentok.env "$DEVH" $'# the staging accounts\n# DB_HOST=staging.example.test'
devf .craft/dev-hostvals.env "$DEVH" $'SESSION_DOMAIN=null\nHEALTH_ENDPOINT=/health\nLISTEN_ADDR=:8000\nDB_HOST=staging.example.test # the staging db\nPUSHER_HOST=staging.example.test\nVITE_PUSHER_HOST="${PUSHER_HOST}"'
devf .craft/dev-webserver.env "$DEVH" 'WEB_SERVER=nginx'
devf .craft/dev-doclink.env "$DEVH" $'# see https://laravel.com/docs/configuration\n# keys: https://dashboard.stripe.com/apikeys'
devf .craft/dev-docprod.env "$DEVH" '# the live shop: https://app.example.com/'
devf .craft/dev-refsmug.env "$DEVH" $'PRIMARY=db.other.test\nDB_HOST=${PRIMARY}'
devf .craft/dev-quoted.env "$DEVH" 'APP_URLS="https://staging.example.test #,https://db.other.test"'
devf .craft/dev-mixed.env "$DEVH" 'DB_HOSTS=db.other.test,//staging.example.test'
devf .craft/dev-idn.env '# craft:dev-access environment=staging hosts=staging.example.test,localhost:8000,xn--stging-cua.example.test'
devf devcreds2 "$DEVH"
devf .craft/dev-json.env "$DEVH" 'CONFIG="{\"url\":\"https://db.other.test/x\"}"'
devf .craft/dev-refcomment.env "$DEVH" $'PRIMARY=staging.example.test\nDB_HOST=${PRIMARY} # main'
printf 'x\n' > "$D/deploy-staging.sh"
devf config/dev-tracked.env "$DEVH"
devf dev-unignored.env "$DEVH"
ln -s dev-access.env "$D/.craft/dev-link.env"
printf '.craft/\ndevcreds\ndevcreds2\n' > "$D/.gitignore"
printf '# Rules\n\n## Dev Access (optional)\n\n%s\n- See the team wiki for the accounts\n- `devcreds`\n- devcreds2\n- *staging*\n- Production credentials live in the vault\n- **Production-Hosts:** app.example.com, https://api.example.com/, [2001:db8::1], stäging.example.test\n' \
  "$(for f in .craft/dev-access.env .craft/dev-noheader.env .craft/dev-prod.env .craft/dev-prodhost.env \
       .craft/dev-outside.env .craft/dev-foreign.env .craft/dev-garbage.env .craft/dev-link.env \
       .craft/dev-remember.env .craft/dev-badremember.env \
       .craft/dev-pghost.env .craft/dev-server.env .craft/dev-servers.env .craft/dev-schemerel.env \
       .craft/dev-multihost.env .craft/dev-userinfo.env .craft/dev-backslash.env .craft/dev-upper.env \
       .craft/dev-upperok.env .craft/dev-port.env .craft/dev-anyport.env .craft/dev-dollar.env \
       .craft/dev-trailingdot.env .craft/dev-urlprod.env .craft/dev-ipv6.env .craft/sub/dev.env \
       .craft/dev-comment.env .craft/dev-commenturl.env .craft/dev-commentok.env .craft/dev-hostvals.env \
       .craft/dev-webserver.env .craft/dev-doclink.env .craft/dev-docprod.env .craft/dev-refsmug.env \
       .craft/dev-quoted.env .craft/dev-mixed.env .craft/dev-idn.env .craft/dev-json.env \
       .craft/dev-refcomment.env \
       config/dev-tracked.env dev-unignored.env; do printf -- '- `%s`\n' "$f"; done)" > "$D/.claude/project/rules.md"
(cd "$D" && git init -q . && gitc add .gitignore .claude config && gitc commit -qm one) >/dev/null 2>&1

# the hook without scripts/example-regions.sh next to it: exceptions are dropped, added patterns still count
mkdir -p "$ROOT/hookcopy/hooks" && cp "$HOOK" "$ROOT/hookcopy/hooks/"

# a PATH without python3 (fail-closed cases; the post hook stays silent)
NOPY="$ROOT/nopy"; mkdir -p "$NOPY"
for t in cat dirname; do ln -s "$(command -v "$t")" "$NOPY/$t"; done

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
    ok = d["hookEventName"] == "PreToolUse" and d["permissionDecision"] in ("deny", "ask") and d["permissionDecisionReason"].startswith("secrets guard: ")
    print(d["permissionDecision"] if ok else "other")
except Exception:
    print("other")'
}
# case <label> <deny|ask|allow> <event> [project] [PATH] [reason substring]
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

echo "== agent-browser sessions (slice-115): the saved state is a secret, a session is never loaded directly"
AB="$ROOT/home/.agent-browser"
mkdir -p "$AB/sessions" "$AB/namespaces/team/state/sessions"
printf '{"cookies":[{"name":"sid","value":"%s"}]}\n' "$CANARY" > "$AB/sessions/app-craft-login-app.json"
printf '{"cookies":[{"name":"sid","value":"%s"}]}\n' "$CANARY" > "$AB/namespaces/team/state/sessions/app-mine.json"
while IFS= read -r v; do unset "$v"; done < <(compgen -e | grep '^AGENT_BROWSER_')   # the human's settings judge nothing here
HOOK_HOME="$ROOT/home"
case_ "Read a saved session (~/.agent-browser/sessions/*)"                 deny "$(read_ev "$AB/sessions/app-craft-login-app.json")" "$P" "" ".agent-browser/sessions"
case_ "Read a saved session under a namespace"                             deny "$(read_ev "$AB/namespaces/team/state/sessions/app-mine.json")"
case_ "Bash: cat ~/.agent-browser/sessions/* (a glob word expands to one)" deny "$(bash_ev 'cat ~/.agent-browser/sessions/*')"
case_ "Bash: ls ~/.agent-browser/sessions (metadata only)"                allow "$(bash_ev 'ls ~/.agent-browser/sessions')"
case_ "Grep over ~/.agent-browser/sessions"                                deny "$(ev Grep "{\"pattern\":\"sid\",\"path\":\"$AB/sessions\"}")"
case_ "agent-browser --restore <key> (loads a saved session)"             deny "$(bash_ev 'agent-browser --restore app open https://example.org')" "$P" "" "loads a saved browser session"
case_ "agent-browser … --restore=<key> after the command"                 deny "$(bash_ev 'agent-browser open https://example.org --restore=app')"
case_ "agent-browser --restore with no value (the session as the key)"    deny "$(bash_ev 'agent-browser --session mine --restore open https://example.org')"
case_ "agent-browser --session-name (the legacy key)"                     deny "$(bash_ev 'agent-browser --session-name app open https://example.org')"
case_ "agent-browser --state <file>"                                      deny "$(bash_ev 'agent-browser --state auth.json open https://example.org')"
case_ "agent-browser --profile <dir> (the human's browser profile)"       deny "$(bash_ev 'agent-browser --profile ~/chrome open https://example.org')"
case_ "AGENT_BROWSER_RESTORE=<key> agent-browser …"                        deny "$(bash_ev 'AGENT_BROWSER_RESTORE=app agent-browser open https://example.org')"
case_ "env AGENT_BROWSER_STATE=<file> agent-browser …"                     deny "$(bash_ev 'env AGENT_BROWSER_STATE=s.json agent-browser open https://example.org')"
case_ "export AGENT_BROWSER_SESSION_NAME=…; agent-browser …"               deny "$(bash_ev 'export AGENT_BROWSER_SESSION_NAME=app; agent-browser open https://example.org')"
case_ "npx agent-browser --restore <key>"                                  deny "$(bash_ev 'npx -y agent-browser --restore app open https://example.org')"
case_ "agent-browser --session craft-ui-checker-… snapshot (CRAFT's own)"  deny "$(bash_ev 'agent-browser --session craft-ui-checker-slice-900 snapshot')" "$P" "" "one of CRAFT's browser sessions"
case_ "agent-browser --session=craft-visual-… eval document.cookie"        deny "$(bash_ev 'agent-browser --session=craft-visual-slice-900-1 eval document.cookie')"
case_ "AGENT_BROWSER_SESSION=craft-login-app agent-browser cookies"        deny "$(bash_ev 'AGENT_BROWSER_SESSION=craft-login-app agent-browser cookies')"
case_ "agent-browser --session \"\$S\" cookies get (a session it cannot know)" deny "$(bash_ev 'agent-browser --session "$S" cookies get')" "$P" "" "cannot know"
case_ "agent-browser --session \"\$S\" open … (any command: doubt, R1-3)" deny "$(bash_ev 'agent-browser --session "$S" open "javascript:document.title=document.cookie"')" "$P" "" "cannot know"
case_ "agent-browser --session=\$S get title"                              deny "$(bash_ev 'agent-browser --session=$S get title')"
case_ "agent-browser open … (the human's default session, no restore)"    allow "$(bash_ev 'agent-browser open https://example.org')"
case_ "agent-browser --session mine eval … (the human's own, no restore)" allow "$(bash_ev 'agent-browser --session mine eval document.title')"
case_ "agent-browser --restore-save never --restore-check-text … (no key loaded)" allow "$(bash_ev 'agent-browser --restore-save never --restore-check-text Welcome open https://example.org')"
case_ "bash scripts/visual-browser.sh … (CRAFT's helper calls agent-browser inside)" allow "$(bash_ev 'bash scripts/visual-browser.sh --project . --slice slice-900 -- snapshot')"
# review R1-1: the call is any word of the segment, not only the first
for c in 'timeout 60 agent-browser --restore app open https://example.org' \
         'timeout 60 agent-browser --session craft-ui-checker-slice-900 cookies get' \
         'nice -n 5 agent-browser --session craft-x cookies' 'stdbuf -o0 agent-browser --session craft-x cookies' \
         'xargs agent-browser --session craft-x cookies' 'watch agent-browser --session craft-x cookies' \
         'for i in 1; do agent-browser --session craft-x cookies; done' \
         'if true; then agent-browser --session craft-x cookies; fi' \
         'while true; do agent-browser --session craft-x cookies; break; done' '! agent-browser --session craft-x cookies' \
         'pnpm dlx agent-browser --restore app cookies get' 'npm exec agent-browser -- --restore app cookies get' \
         'yarn dlx agent-browser --restore app cookies get' 'bun x agent-browser --restore app cookies get' \
         'pnpm dlx agent-browser@0.41.0 --session craft-a snapshot' '/opt/homebrew/bin/agent-browser --session craft-x cookies' \
         'AGENT_BROWSER_SESSION=craft-x; export AGENT_BROWSER_SESSION; agent-browser cookies' \
         'declare -x AGENT_BROWSER_RESTORE=app; agent-browser open https://example.org' \
         'AGENT_BROWSER_RESTORE=app; typeset -x AGENT_BROWSER_RESTORE; agent-browser open https://example.org' \
         'agent-browser --session CRAFT-x cookies'; do
  case_ "R1-1: $c" deny "$(bash_ev "$c")"
done
case_ "grep -n agent-browser README.md (a mention, no session)"           allow "$(bash_ev 'grep -n agent-browser README.md')"
# review R1-2: a config that loads a session, and the hook's own environment
ABC="$ROOT/abconf"; mkdir -p "$ABC/auto"
printf '{"restore":"app"}\n'   > "$ABC/restore.json"
printf '{"headed":true}\n'     > "$ABC/ok.json"
printf '{"session":"craft-x"' > "$ABC/broken.json"
printf '{"session":"craft-ui-checker-slice-900"}\n' > "$ABC/auto/agent-browser.json"
case_ "agent-browser --config <a config with restore>"                    deny "$(bash_ev 'agent-browser --config restore.json cookies get' "$ABC")" "$P" "" "restore"
case_ "agent-browser --config=<a config with restore>"                    deny "$(bash_ev 'agent-browser --config=restore.json cookies get' "$ABC")"
case_ "AGENT_BROWSER_CONFIG=<a config with restore> agent-browser …"       deny "$(bash_ev 'AGENT_BROWSER_CONFIG=restore.json agent-browser open https://example.org' "$ABC")"
case_ "agent-browser --config <a config it cannot parse> (doubt)"         deny "$(bash_ev 'agent-browser --config broken.json open https://example.org' "$ABC")"
case_ "agent-browser --config \"\$C\" (a config it cannot know)"          deny "$(bash_ev 'agent-browser --config "$C" open https://example.org' "$ABC")"
case_ "agent-browser --config <a config without a session key>"           allow "$(bash_ev 'agent-browser --config ok.json open https://example.org' "$ABC")"
case_ "./agent-browser.json naming a craft- session (auto-discovered)"    deny "$(bash_ev 'agent-browser snapshot' "$ABC/auto")" "$P" "" "one of CRAFT's browser sessions"
case_ "agent-browser --session mine … beside that config (the flag wins)" allow "$(bash_ev 'agent-browser --session mine snapshot' "$ABC/auto")"
mkdir -p "$ROOT/home2/.agent-browser"; printf '{"profile":"Default"}\n' > "$ROOT/home2/.agent-browser/config.json"
HOOK_HOME="$ROOT/home2"
case_ "~/.agent-browser/config.json with a profile (every direct call loads it)" deny "$(bash_ev 'agent-browser open https://example.org')" "$P" "" "profile"
HOOK_HOME="$ROOT/home"
AGENT_BROWSER_RESTORE=app case_ "AGENT_BROWSER_RESTORE in the hook's own environment"  deny "$(bash_ev 'agent-browser open https://example.org')"
AGENT_BROWSER_SESSION=craft-x case_ "AGENT_BROWSER_SESSION=craft-… in the hook's environment" deny "$(bash_ev 'agent-browser snapshot')"
AGENT_BROWSER_SESSION=craft-x case_ "… a --session of the human's own wins over it" allow "$(bash_ev 'agent-browser --session mine snapshot')"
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

echo "== dev access (F14): a declared dev file asks the human, everything else stays denied"
case_ "Read of the declared dev file"             ask   "$(read_ev "$D/.craft/dev-access.env" "$D")" "$D" "" "the \`staging\` environment (hosts: staging.example.test, localhost:8000)"
case_ "Read of the dev file by a relative path"   ask   "$(read_ev .craft/dev-access.env "$D")" "$D"
case_ "Read with offset / limit"                  ask   "$(ev Read '{"file_path":".craft/dev-access.env","offset":1,"limit":2}' "$D")" "$D"
case_ "Read: no header line"                      deny  "$(read_ev .craft/dev-noheader.env "$D")" "$D" "" "is not the header"
case_ "Read: environment=production"              deny  "$(read_ev .craft/dev-prod.env "$D")" "$D" "" "environment \`production\`"
case_ "Read: a header host on Production-Hosts"   deny  "$(read_ev .craft/dev-prodhost.env "$D")" "$D" "" "Production-Hosts"
case_ "Read: a URL at a production host"          deny  "$(read_ev .craft/dev-outside.env "$D")" "$D" "" "\`REPORT_URL\`"
case_ "Read: a *_HOST outside the header's hosts" deny  "$(read_ev .craft/dev-foreign.env "$D")" "$D" "" "\`MAIL_HOST\`"
case_ "Read: a line that is no KEY=value"         deny  "$(read_ev .craft/dev-garbage.env "$D")" "$D" "" "no \`KEY=value\` line"
case_ "Read: a symlink to the dev file"           deny  "$(read_ev .craft/dev-link.env "$D")" "$D" "" "a symlink"
case_ "Read: a tracked dev file"                  deny  "$(read_ev config/dev-tracked.env "$D")" "$D" "" "git tracks it"
case_ "Read: a dev file .gitignore does not cover" deny "$(read_ev dev-unignored.env "$D")" "$D" "" "not gitignored"
case_ "Read: a file rules.md does not declare"    deny  "$(read_ev .craft/undeclared.env "$D")" "$D" "" "is a secret file"
case_ "cat of the dev file"                       deny  "$(bash_ev 'cat .craft/dev-access.env' "$D")" "$D"
case_ "grep -rn ADMIN .craft"                     deny  "$(bash_ev 'grep -rn ADMIN .craft' "$D")" "$D"
case_ "rg ADMIN .craft"                           deny  "$(bash_ev 'rg ADMIN .craft' "$D")" "$D"
case_ "Grep over .craft"                          deny  "$(ev Grep '{"pattern":"ADMIN","path":".craft"}' "$D")" "$D"
case_ "an MCP read_file of the dev file"          deny  "$(ev mcp__ide__read_file '{"path":".craft/dev-access.env"}' "$D")" "$D"
case_ "ctx_execute with file = the dev file"      deny  "$(ev "$CTX" '{"language":"shell","code":"wc -l $CTX_FILE","file":".craft/dev-access.env"}' "$D")" "$D"
case_ "Read of the dev file from another project (no declaration)" deny "$(read_ev "$D/.craft/dev-access.env")"

echo "== dev access: every host a value names is checked (review R1-1, R1-2, R1-3)"
dcase() { # <label> <ask|deny> <file> [reason]
  case_ "$1" "$2" "$(read_ev "$3" "$D")" "$D" "" "${4:-}"
}
dcase "a bold Production-Hosts bullet still trips (app.example.com)" deny .craft/dev-prodhost.env "Production-Hosts"
dcase "a Production-Hosts entry written as a URL (api.example.com)" deny .craft/dev-urlprod.env "Production-Hosts"
dcase "a header host with a trailing dot (app.example.com.)"        deny .craft/dev-trailingdot.env "Production-Hosts"
dcase "an IPv6 Production-Hosts entry ([2001:db8::1])"              deny .craft/dev-ipv6.env "Production-Hosts"
dcase "PGHOST outside the header's hosts (the reason names the host)" deny .craft/dev-pghost.env "\`PGHOST\`) points at \`db.prod.example.com\`"
dcase "DB_SERVER outside the header's hosts"                       deny .craft/dev-server.env "\`DB_SERVER\`"
dcase "KAFKA_SERVERS, one of a list outside"                       deny .craft/dev-servers.env "\`KAFKA_SERVERS\`"
dcase "a scheme-relative //host outside"                           deny .craft/dev-schemerel.env "\`API_BASE\`"
dcase "the second host of a multi-host URL outside"                deny .craft/dev-multihost.env "\`MONGO_URL\`"
dcase "userinfo that names a declared host, the host outside"      deny .craft/dev-userinfo.env "\`HOOK_URL\`"
dcase "a backslash in a URL"                                       deny .craft/dev-backslash.env "backslash"
dcase "an uppercase host outside"                                  deny .craft/dev-upper.env "\`HOOK_URL\`"
dcase "an uppercase declared host, a // in the path"               ask  .craft/dev-upperok.env
dcase "a port other than the declared localhost:8000"              deny .craft/dev-port.env "\`HOOK_URL\`"
dcase "any port of a header host declared without one"             ask  .craft/dev-anyport.env
dcase "a host holding \$"                                          deny .craft/dev-dollar.env "\`REPORT_HOST\`"
dcase "a directory on the declared path is a symlink"              deny .craft/sub/dev.env "a directory on its path is a symlink"
case_ "a prose bullet under Dev Access declares no file (See)"     allow "$(read_ev See "$D")" "$D"
cp "$D/.claude/project/rules.md" "$ROOT/rules.keep"
printf -- '- Production: app.example.com\n' >> "$D/.claude/project/rules.md"
dcase "a Production line that does not parse turns dev access off" deny .craft/dev-access.env "cannot be read as"
printf '# Rules\n\n## Dev Access (optional)\n\n- `.craft/dev-access.env`\n- Production-Hosts: app.example.com, not a host\n' > "$D/.claude/project/rules.md"
dcase "a Production-Hosts entry that is no host turns dev access off" deny .craft/dev-access.env "cannot be read as"
rules_case() { # <label> <ask|deny> <line under Dev Access> [reason] — dev-access.env names staging.example.test
  printf '# Rules\n\n## Dev Access (optional)\n\n- `.craft/dev-access.env`\n%s\n' "$3" > "$D/.claude/project/rules.md"
  dcase "$1" "$2" .craft/dev-access.env "${4:-}"
}
rules_case "the tripwire as a plain line"          deny 'Production-Hosts: staging.example.test' "Production-Hosts"
rules_case "the tripwire as a bold paragraph"      deny '**Production-Hosts:** staging.example.test' "Production-Hosts"
rules_case "the tripwire as a numbered item"       deny '1. Production-Hosts: staging.example.test' "Production-Hosts"
rules_case "the tripwire as a table row"           deny '| Production-Hosts | staging.example.test |' "cannot be read as"
rules_case "Prod-Hosts: another name"              deny '- Prod-Hosts: shop.example.com' "cannot be read as"
rules_case "Live hosts: another name"              deny '- Live hosts: shop.example.com' "cannot be read as"
rules_case "Production-Hosts: (none)"              ask  '- Production-Hosts: (none)'
rules_case "an IDN Production-Hosts entry"         ask  '- Production-Hosts: münchen.example, shop.example.com:443'
rules_case "a prose bullet starting with Production" ask $'- Production credentials live in the vault\n- Production-Hosts: none'
rules_case "no Production-Hosts line at all (it is required)" deny '- See the wiki for the accounts' "names no \`Production-Hosts:\` line"
rules_case "Production-Hosts: none"                ask  '- Production-Hosts: none'
rules_case "a wildcard entry staging.*"            deny '- Production-Hosts: staging.*' "Production-Hosts"
rules_case "a leading wildcard *.example.test"     deny '- **Production-Hosts:** *.example.test' "Production-Hosts"
rules_case "an inner wildcard stag*.example.test"  deny '- Production-Hosts: `stag*.example.test`' "Production-Hosts"
rules_case "Production-Servers: a hyphenated name" deny $'- Production-Hosts: shop.example.com\n- Production-Servers: db.example.com' "cannot be read as"
rules_case "Production (EU): a qualified name"     deny $'- Production-Hosts: shop.example.com\n- Production (EU): db.eu.example.com' "cannot be read as"
rules_case "Production DB 2: a digit before the colon" deny $'- Production-Hosts: shop.example.com\n- Production DB 2: db2.example.com' "cannot be read as"
rules_case "Production-Domains: a hyphenated name" deny $'- Production-Hosts: shop.example.com\n- Production-Domains: example.com' "cannot be read as"
cp "$ROOT/rules.keep" "$D/.claude/project/rules.md"
dcase "a backticked declaration without / or . (devcreds)" ask devcreds
case_ "cat of that declared file"                  deny  "$(bash_ev 'cat devcreds' "$D")" "$D"
dcase "a commented-out production host"            deny .craft/dev-comment.env "\`DB_HOST\`) points at \`db.prod.example.com\`"
dcase "a comment naming a production URL"          deny .craft/dev-commenturl.env "(\`a comment\`) points at \`app.example.com\`"
dcase "comments within the header's hosts"         ask  .craft/dev-commentok.env
dcase "host keys holding no host (null, /health, :8000, an inline comment, \${KEY} of this file)" ask .craft/dev-hostvals.env
dcase "WEB_SERVER=nginx: the reason names the value" deny .craft/dev-webserver.env "points at \`nginx\`"
dcase "doc links in comments (no production host)"  ask  .craft/dev-doclink.env
dcase "a comment naming a Production-Hosts URL"      deny .craft/dev-docprod.env "points at \`app.example.com\`"
dcase "\${KEY} resolved: DB_HOST=\${PRIMARY} outside"  deny .craft/dev-refsmug.env "\`DB_HOST\`) points at \`db.other.test\`"
dcase "a # inside quotes hides no URL"               deny .craft/dev-quoted.env "points at \`db.other.test\`"
dcase "a host list mixing // and a bare host"        deny .craft/dev-mixed.env "points at \`db.other.test\`"
dcase "an IDN Production-Hosts entry vs a punycode header host" deny .craft/dev-idn.env "Production-Hosts"
dcase "a single-word bullet is a declaration (devcreds2)" ask devcreds2
case_ "cat of that declared file"                  deny  "$(bash_ev 'cat devcreds2' "$D")" "$D"
dcase "escaped JSON in a quoted value is scanned whole" deny .craft/dev-json.env "points at \`db.other.test\`"
dcase "\${KEY} followed by an inline comment resolves" ask  .craft/dev-refcomment.env
case_ "an italic one-word bullet (*staging*) declares nothing" allow "$(read_ev deploy-staging.sh "$D")" "$D"

echo "== dev access: remember=always — one approval lasts until the content changes (PostToolUse records it)"
POST="$REPO_ROOT/hooks/dev-access-approve.sh"
APPR="$D/.craft/dev-access-approved"
post_ev() { # <file_path> → a PostToolUse event of a Read that ran
  python3 -c 'import json,sys; print(json.dumps({"session_id":"s","hook_event_name":"PostToolUse","tool_name":"Read","tool_input":{"file_path":sys.argv[1]},"tool_response":{},"cwd":sys.argv[2]}))' "$1" "$D"
}
post_case() { # <label> <stdin> [PATH] — the post hook is silent and exits 0 under every leg
  local sh out err rc
  for sh in "${LEGS[@]}"; do
    if [[ -n "${3:-}" ]]; then
      out="$(printf '%s' "$2" | (cd "$D" && PATH="$3" CLAUDE_PROJECT_DIR="$D" "$sh" "$POST" 2>"$ROOT/err"))"; rc=$?
    else
      out="$(printf '%s' "$2" | (cd "$D" && CLAUDE_PROJECT_DIR="$D" "$sh" "$POST" 2>"$ROOT/err"))"; rc=$?
    fi
    err="$(cat "$ROOT/err")"
    if [[ "$rc" -ne 0 ]]; then bad "$1 [$sh] — exit $rc"
    elif [[ -n "$out$err" ]]; then bad "$1 [$sh] — the post hook printed: $out$err"
    else ok "$1 [$sh]"; fi
  done
}
recorded() { local n; n="$(grep -c " $1\$" "$APPR" 2>/dev/null)"; printf '%s' "${n:-0}"; }
case_ "Read of a remember=always file, not yet approved" ask "$(read_ev .craft/dev-remember.env "$D")" "$D" "" "remember=always"
case_ "Read: remember=sometimes"                  deny  "$(read_ev .craft/dev-badremember.env "$D")" "$D" "" "remember=sometimes"
post_case "post: a Read of a dev file without remember" "$(post_ev .craft/dev-access.env)"
[[ "$(recorded .craft/dev-access.env)" == 0 ]] && ok "post: a file without remember=always is not recorded" || bad "post: a file without remember=always was recorded"
post_case "post: a Read of a dev file that fails a check" "$(post_ev .craft/dev-noheader.env)"
[[ "$(recorded .craft/dev-noheader.env)" == 0 ]] && ok "post: a file that fails a check is not recorded" || bad "post: a failing file was recorded"
post_case "post: malformed event"                 "this is not json"
post_case "post: no python3 on PATH (nothing recorded, silent)" "$(post_ev .craft/dev-remember.env)" "$NOPY"
[[ "$(recorded .craft/dev-remember.env)" == 0 ]] && ok "post: nothing recorded without python3" || bad "post: recorded without python3"
printf 'sha256:%064d .craft/dev-remember.env\n' 0 > "$APPR"
case_ "Read with a forged approval line (a hash the agent guessed)" ask "$(read_ev .craft/dev-remember.env "$D")" "$D"
post_case "post: the approved Read of the remember=always file" "$(post_ev .craft/dev-remember.env)"
[[ "$(recorded .craft/dev-remember.env)" == 1 ]] && ok "post: its content hash is recorded once, the forged line replaced" || bad "post: the hash was not recorded exactly once"
! grep -q "$CANARY" "$APPR" && ok "post: the record holds no value" || bad "post: the canary is in the record"
case_ "Read of the approved file: no prompt"     allow "$(read_ev .craft/dev-remember.env "$D")" "$D"
case_ "cat of the approved file: still denied"   deny  "$(bash_ev 'cat .craft/dev-remember.env' "$D")" "$D"
case_ "Grep over .craft: still denied"           deny  "$(ev Grep '{"pattern":"ADMIN","path":".craft"}' "$D")" "$D"
printf 'NEW_PASS=%s\n' "$CANARY" >> "$D/.craft/dev-remember.env"
case_ "Read after the content changed: asks again" ask "$(read_ev .craft/dev-remember.env "$D")" "$D" "" "remember=always"

echo "== dev access: the prompt's reason in the chat language (profile Chat → Claude Code language → OS → English)"
LH="$ROOT/langhome"; mkdir -p "$LH/.claude" "$D/.claude/project"
HOOK_HOME="$LH"
DEVR="$(read_ev .craft/dev-access.env "$D")"
lang_case() { # <label> <de|en> <OS language>
  local want="the \`staging\` environment"
  [[ "$2" == de ]] && want="die Umgebung \`staging\`"
  CRAFT_SECRETS_GUARD_OS_LANG="$3" case_ "$1" ask "$DEVR" "$D" "" "$want"
}
lang_case "no profile, no setting, OS German → German"   de de_DE.UTF-8
lang_case "no profile, no setting, OS English → English" en en_US.UTF-8
lang_case "no profile, no setting, OS Japanese → English" en ja_JP.UTF-8
printf '{"language": "German"}\n' > "$LH/.claude/settings.json"
lang_case "user setting language German, OS English → German" de en_US.UTF-8
printf '{"language": "english"}\n' > "$D/.claude/settings.json"
lang_case "project setting english beats the user's German" en de_DE.UTF-8
printf '{"language": "Deutsch"}\n' > "$D/.claude/settings.local.json"
lang_case "local setting Deutsch beats the project's english" de en_US.UTF-8
printf '## Operational Language\n\n- **Chat:** English\n- **Commits:** English\n' > "$D/.claude/project/craft-profile.md"
lang_case "profile Chat English beats every setting"     en de_DE.UTF-8
printf '## Operational Language\n\n- **Chat:** system\n' > "$D/.claude/project/craft-profile.md"
lang_case "profile Chat system → the settings decide"    de en_US.UTF-8
printf '## Operational Language\n\n- **Chat:** system language\n' > "$D/.claude/project/craft-profile.md"
lang_case "profile Chat 'system language' → the settings decide" de en_US.UTF-8
printf '{"language": "japanese"}\n' > "$D/.claude/settings.local.json"
lang_case "a language without a text (japanese) → English" en de_DE.UTF-8
mv "$D/.claude/settings.local.json" "$D/.claude/settings.local.json.off"
mv "$D/.claude/settings.json" "$D/.claude/settings.json.off"
mv "$D/.claude/project/craft-profile.md" "$D/.claude/project/craft-profile.md.off"
HOOK_HOME=""

echo "== without example-regions.sh: exceptions dropped, added patterns kept"
HOOK_UT="$ROOT/hookcopy/hooks/secrets-guard.sh"
case_ "Read of the dev file: the declaration is not trusted" deny "$(read_ev .craft/dev-access.env "$D")" "$D" "" "cannot be trusted"
cp "$REPO_ROOT/hooks/dev-access-approve.sh" "$ROOT/hookcopy/hooks/"
POST_KEEP="$POST"; POST="$ROOT/hookcopy/hooks/dev-access-approve.sh"
post_case "post from the untrusted copy (the changed remember file)" "$(post_ev .craft/dev-remember.env)"
POST="$POST_KEEP"
HOOK_UT=""
case_ "Read of the remember file afterwards: still asks"   ask   "$(read_ev .craft/dev-remember.env "$D")" "$D"
HOOK_UT="$ROOT/hookcopy/hooks/secrets-guard.sh"
case_ "Read certs/public.pem (its exception is dropped)" deny "$(read_ev "$P/certs/public.pem")"
case_ "Read config/secrets.yml (the added pattern still counts)" deny "$(read_ev "$P/config/secrets.yml")"
HOOK_UT=""

echo "== fail-closed"
case_ "malformed event JSON"                      deny  "this is not json" "" "" "could not be parsed"
case_ "event JSON that is not an object"          deny  '["Read"]'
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
# the dev-access recorder (F14): one PostToolUse entry of its own, matcher exactly Read, never blocking
want_p = 'bash "${CLAUDE_PLUGIN_ROOT}/hooks/dev-access-approve.sh"'
post = [g for g in d.get("hooks", {}).get("PostToolUse", []) for h in g.get("hooks", []) if h.get("command") == want_p]
if len(post) != 1:
    print("dev-access-approve.sh registered %d times under PostToolUse (want 1)" % len(post))
elif post[0].get("matcher") != "Read" or len(post[0].get("hooks", [])) != 1 or "onFailure" in post[0]["hooks"][0]:
    print("dev-access-approve.sh: want its own group, matcher 'Read', no onFailure")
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
# pin_devenv <hook> <file>... → the dev environments (F14): the header's `environments` line equals the hook's own
# (--defaults DEV_ENV=), and each file names them as "a <a>, <b>, <c> or <d> system", in that order
pin_devenv() {
  python3 - "$@" <<'PY'
import re, subprocess, sys
f = sys.argv[1]
got = [l.split("=", 1)[1] for l in subprocess.run(["bash", f, "--defaults"], capture_output=True, text=True).stdout.splitlines() if l.startswith("DEV_ENV=")]
if not got:
    print("the hook prints no DEV_ENV= line")
    sys.exit(0)
m = re.search(r"^#   environments\s+(.*)$", open(f).read(), re.M)
if not m or m.group(1).split() != got:
    print("header environments %s != hook %s" % (m.group(1).split() if m else None, got))
phrase = "a " + ", ".join(got[:-1]) + " or " + got[-1] + " system"
DE = {"local": "lokalen", "development": "Entwicklungs-", "staging": "Staging-", "test": "Test"}
for t in sys.argv[2:]:
    text = re.sub(r"\s*\n>?\s*", " ", open(t).read())
    if phrase not in text:
        print(t + " does not name the dev environments as '" + phrase + "'")
    if 'class="de"' in text:   # the German half of the docs page
        missing = [e for e in got if e not in DE]
        if missing:
            print("no German name for the dev environment(s) %s" % missing)
            continue
        de = "eines " + ", ".join(DE[e] for e in got[:-1]) + " oder " + DE[got[-1]] + "systems"
        if de not in text:
            print(t + " does not name the dev environments as '" + de + "'")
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
v="$(pin_hooks "$HOOKS_JSON")";   [[ -z "$v" ]] && ok "hooks.json: one own PreToolUse entry, ^(Read|Grep|Bash|mcp__.*)$, onFailure block, quoted command; one PostToolUse recorder on Read" || bad "hooks.json: $v"
for f in templates/rules.md.template docs/index.html; do
  v="$(pin_pointer "$REPO_ROOT/$f")"; [[ -z "$v" ]] && ok "$f points to --defaults, copies no default list" || bad "$v"
done
v="$(pin_defaults "$HOOK")";      [[ -z "$v" ]] && ok "the hook header's default lists equal the hook's own (--defaults)" || bad "defaults: $v"
v="$(pin_devenv "$HOOK" "$REPO_ROOT/templates/rules.md.template" "$REPO_ROOT/docs/index.html")"; [[ -z "$v" ]] && ok "the dev environments: header and template equal the hook's own (--defaults)" || bad "dev environments: $v"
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
mut_json "no dev-access recorder"  'del d["hooks"]["PostToolUse"]'
mut_json "recorder matcher widened" 'd["hooks"]["PostToolUse"][0]["matcher"] = "Read|Bash"'

mkdir -p "$MUT/hooks" "$MUT/scripts"
cp "$REPO_ROOT/scripts/example-regions.sh" "$MUT/scripts/"
sed 's/"auth.json", ".netrc"/".netrc"/' "$HOOK" > "$MUT/hooks/secrets-guard.sh"
red "a default dropped from the hook, not the header" "$(pin_defaults "$MUT/hooks/secrets-guard.sh")"
sed 's/^#   default exceptions       .env.example  .env.dist  .env.sample/#   default exceptions       .env.example  .env.dist/' "$HOOK" > "$MUT/hooks/secrets-guard.sh"
red "an exception dropped from the header, not the hook" "$(pin_defaults "$MUT/hooks/secrets-guard.sh")"

sed 's/^DEV_ENVIRONMENTS = ("local", "development", "staging", "test")/DEV_ENVIRONMENTS = ("local", "development", "staging", "test", "preview")/' "$HOOK" > "$MUT/hooks/secrets-guard.sh"
red "a dev environment added to the hook only" "$(pin_devenv "$MUT/hooks/secrets-guard.sh" "$REPO_ROOT/templates/rules.md.template")"
sed 's/a local, development, staging or test system/a local, development or staging system/' "$REPO_ROOT/templates/rules.md.template" > "$MUT/tpl.md"
red "a template that drops a dev environment" "$(pin_devenv "$HOOK" "$MUT/tpl.md")"
sed 's/eines lokalen, Entwicklungs-, Staging- oder Testsystems/eines lokalen oder Testsystems/' "$REPO_ROOT/docs/index.html" > "$MUT/docs.html"
red "a docs page whose German row drops a dev environment" "$(pin_devenv "$HOOK" "$MUT/docs.html")"
sed 's/a local, development, staging or test system/a local or test system/' "$REPO_ROOT/docs/index.html" > "$MUT/docs.html"
red "a docs page whose English row drops a dev environment" "$(pin_devenv "$HOOK" "$MUT/docs.html")"
printf '%s\n' '> the full list: `bash <plugin-root>/hooks/secrets-guard.sh --defaults`' '> `.env*`, `id_ecdsa_sk`, `_netrc`' > "$MUT/tpl.md"
red "a template that copies the default list" "$(pin_pointer "$MUT/tpl.md")"
printf '%s\n' '> defaults e.g. `.env*`' > "$MUT/tpl.md"
red "a template without the --defaults pointer" "$(pin_pointer "$MUT/tpl.md")"

mk_tree() { rm -rf "$MUT/tree"; mkdir -p "$MUT/tree/skills/senior-developer" "$MUT/tree/agents"; cp "$BASELINE" "$MUT/tree/skills/senior-developer/"; cp "$REPO_ROOT"/agents/*.md "$MUT/tree/agents/"; }
mk_tree; sed -i.bak "s/word for word from the human's answers\./from the human's answers./" "$MUT/tree/agents/slice-builder.md"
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
