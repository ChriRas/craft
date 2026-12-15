#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# test-secrets-mask.sh — self-contained tests for the secrets mask (F13, slice-110): the PostToolUse hook
# hooks/secrets-mask.sh, which runs hooks/secrets-guard.sh --mask on every tool's output, and its hooks.json entry.
# Run it directly:
#
#   bash scripts/test-secrets-mask.sh
#
# The fixture project holds REAL secret files (dotenv, a PEM key, a nested .env, a .env in a git worktree), a
# .env.example, and a dev file declared under ## Dev Access; each value is one canary. Every case feeds a real
# PostToolUse event — in the tool_response shapes a headless probe captured from Claude Code 2.1.347 (slice-110
# sub-task 1: Bash, Read, Grep, an MCP tool's content blocks, a failed call's string) — into the hook and asserts
# what the model would see: each canary replaced by ‹masked:KEY›, the shape unchanged (same keys, every non-string
# value equal), and no output at all without a hit. Every case runs under the bash this harness runs in and under
# /bin/bash (3.2 on macOS); any stderr text fails. An unreadable file or directory holds no value (review R2-8: the
# same uid's tools cannot print it). Fail-closed: doubt (forced through CRAFT_MASK_FORCE_DOUBT, a seam that can only
# withhold) withholds the output (shape and image blocks kept, no canary); no python3 and an unparsable event print nothing (the PreToolUse guard denies every guarded call
# without python3). Time bounds: a 1 MB output over a tree of 10,000 files. Pins: the hooks.json entry (matcher
# `.*`, the quoted command) and the wrapper's one line. Mutated copies of the guard (the minimum length, the dev-file
# exclusion, the longest-first order, the withholding, the substring name rule, git's probe flags, the recursion into
# submodules) must go red; the unchanged tree is the positive control.
# What this harness cannot show: that Claude Code hands the replacement to the model — the probe did, and Phase 5
# does in a --plugin-dir session. It writes nothing outside its own mktemp directory (removed on exit).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
HOOKS_JSON="$REPO_ROOT/hooks/hooks.json"
OLD_BASH=/bin/bash
BASH_NOW="$(command -v bash)"

PASS=0
FAIL=0
ok()  { printf '  PASS  %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL  %s\n' "$1"; FAIL=$((FAIL + 1)); }
command -v python3 >/dev/null 2>&1 || { echo "FATAL: python3 is required" >&2; exit 2; }
[[ -x "$OLD_BASH" ]] || { echo "FATAL: $OLD_BASH not found" >&2; exit 2; }
for f in hooks/secrets-mask.sh hooks/secrets-guard.sh scripts/example-regions.sh; do
  [[ -f "$REPO_ROOT/$f" ]] || { echo "FATAL: $f is missing"; echo "RESULT: 0 passed, 1 failed"; exit 1; }
done

ROOT="$(mktemp -d)"
trap 'chmod -R u+rw "$ROOT" 2>/dev/null; rm -rf "$ROOT"' EXIT
ROOT="$(cd "$ROOT" && pwd -P)"

# --- the fixture projects -------------------------------------------------------------------------------------------
# A value is secret by its key's name or by looking random (review R1-1); every other one stays. Canaries named C_*.
P="$ROOT/proj"; WT="$ROOT/proj-wt"
mkdir -p "$P/config" "$P/app/sub" "$P/app/crlf" "$P/link" "$P/locked" "$P/.claude/project"
C_DB="cnryDb7Q2xLm"; C_TOK="cnryTok9Vw31"; C_QUO="cnry quoted 55"; C_SPC="cnrySpaced4Jj"; C_TAB="cnryTab3Hh7k"
C_ESC='cnry"Esc9q2'; C_PEMENV="cnryPemEnvLine8Qq"; C_PEMESC="cnryPemEscLine3Ww"; C_RAND="cnryR4nd0mX9kQ2vB7tZ"
C_URL="cnryUrlPw77x"; C_LONG="cnryLong0001"; C_LONGER="cnryLong0001Plus"; C_BOTH="cnryBoth2Kk9"
C_PEM="cnryPemLineQ8Zk2w"; C_NEST="cnryNest4Hh0"; C_WT="cnryWtree6Pq1"; C_EX="cnryExampl3e"; C_DEV="cnryDevStg8Rr"
C_SAMPLE="cnrySampleUntr4"; C_JWT="eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJjbnJ5In0.cnryJwtSig7Pq2"
C_GHTOK="ghp_cnryGhTok9Xx2Ww4"; C_SENTRY="cnry0123456789abcdef0123456789ab"; C_ATPW="Pa@sscnryAt5"
C_GCP="cnryGcpLineK4Vv8"; C_FIRE="cnryFireLineM2Bb6"; C_SLASH="/k3Fq9ZxPq7Wm2Lr8cnry"
C_UNC="cnryUnclosed3Nn"; C_PAD="Q2FuYXJ5UGFkZGVkVmFsdWVYeQ=="; C_CONF="cnryConfDir5Gg"
C_NESTREPO="cnryNestRepo8Hh"; C_SUB="cnrySubmod4Kk"
C_CRLF="cnryCrlf5Tt8"; C_BARE="cnrybare0123456789abcdef01234567"; C_NESTDEV="cnryNestDev2Zz"; C_LOCK="cnryLocked6Mm"
cat > "$P/.env" <<EOF
DB_PASSWORD="$C_DB"
export API_TOKEN=$C_TOK # the comment is no part of it
QUOTED_SECRET='$C_QUO'
SPACED_KEY = $C_SPC
TAB_TOKEN=$C_TAB	# a tab before the comment (review R1-5)
ESC_PASSWORD="cnry\"Esc9q2"
PRIVATE_KEY="-----BEGIN RSA PRIVATE KEY-----
$C_PEMENV
-----END RSA PRIVATE KEY-----"
SIGNING_KEY="-----BEGIN PRIVATE KEY-----\n$C_PEMESC\n-----END PRIVATE KEY-----"
APP_ID=$C_RAND
DATABASE_URL=mysql://app:$C_URL@db.example.test/app
APP_ENV=production
DB_HOST=127.0.0.1
APP_URL=http://localhost:8000
SESSION_DRIVER=database
KEY_PATH=/etc/ssl/private/server.pem
SHORT_TOKEN=abc1234
LONG_TOKEN=$C_LONG
LONGER_TOKEN=$C_LONGER
SHARED_PASSWORD=$C_BOTH
JWT_SECRET=changeme-public-1
SAMPLE_TOKEN=$C_SAMPLE
DB_HOST_NAME=cache01.internal.example.net
RDS_ENDPOINT=mydb-instance-1.c9akciq32.eu-central-1.rds.amazonaws.com
S3_BUCKET=acme-prod-assets-2024
DOCKER_IMAGE=registry.example.com/team/app:1.2.3
APP_VERSION=2024.11.3-build17
AUTHOR_NAME="Jane Exampleperson"
AUTH_DRIVER=database
KEYBOARD_LAYOUT=germanqwertz
CACHE_KEY_PREFIX=myapp_cache_
MAIL_PASSWORD=Cnry.2024
SENDGRID_API_KEY=SG.cnryAbc12.cnryDef34xyz
DB_PASS_Q='\$cnryQuoted9'
PGPASSWORD=cnrypgpass1
dbPassword=cnrydbpass2
DB_PASSWORD2=cnrydbpw3x
JWT_TOKEN_TTL=31536000
PRIVATE_KEY_FILE=config/keys/private.pem
VITE_APP_KEY=\${PUSHER_APP_KEY}
SESSION_SAMPLE=$C_JWT
GIT_AUTH_URL=https://$C_GHTOK@github.com/acme/app.git
SENTRY_DSN=https://$C_SENTRY@o1.ingest.sentry.io/1
PG_URL=postgres://app:$C_ATPW@db.example.test/app
GCP_CREDENTIALS_JSON='{"type":"service_account","private_key":"-----BEGIN PRIVATE KEY-----\n$C_GCP\n-----END PRIVATE KEY-----\n"}'
FIREBASE_KEY=-----BEGIN PRIVATE KEY-----\n$C_FIRE\n-----END PRIVATE KEY-----
SLASH_SECRET=$C_SLASH
EOF
printf 'DEMO=%s\nJWT_SECRET=changeme-public-1\n' "$C_EX" > "$P/.env.example"
printf 'SAMPLE_TOKEN=%s\n' "$C_SAMPLE" > "$P/.env.sample"   # untracked: publishes nothing (R2-13)
printf -- '-----BEGIN RSA PRIVATE KEY-----\nProc-Type: 4,ENCRYPTED\n%s\n-----END RSA PRIVATE KEY-----\n' "$C_PEM" > "$P/config/server.key"
printf '%s\n' "$C_BARE" > "$P/config/master.key"
printf 'NESTED_SECRET=%s\n' "$C_NEST" > "$P/app/sub/.env"
printf 'STAGING_PASS=%s\n' "$C_NESTDEV" > "$P/app/sub/.env.staging"
printf 'CRLF_TOKEN=%s\r\nOTHER=x\r\n' "$C_CRLF" > "$P/app/crlf/.env"
printf 'LOCKED_TOKEN=%s\n' "$C_LOCK" > "$P/locked/.env"
ln -s ../missing/.env "$P/link/.env"
mkdir -p "$P/app/unclosed" "$P/config/secrets" "$P/test/fixtures"
printf 'GREETING="Hello world\nUNC_PASSWORD=%s\n' "$C_UNC" > "$P/app/unclosed/.env"
mkdir -p "$P/app/starter"; printf 'OPENAI_API_KEY=\n' > "$P/app/starter/.env"   # a starter file (review R3-3)
printf '%s\n' "$C_PAD" > "$P/config/app.key"
printf 'PROD_CONF_TOKEN=%s\n' "$C_CONF" > "$P/config/secrets/prod.conf"
printf -- '-----BEGIN CERTIFICATE-----\nAAAA\n-----END CERTIFICATE-----\n' > "$P/test/fixtures/cert.pem"
printf '# craft:dev-access environment=staging hosts=staging.example.test\nSTAGING_PASS=%s\nSTAGING_SHARED_PASSWORD=%s\n' \
  "$C_DEV" "$C_BOTH" > "$P/.env.staging"
printf '.env.staging\n' > "$P/.gitignore"
cat > "$P/.claude/project/rules.md" <<'EOF'
# Rules

## Secret Files (optional)

- `config/secrets*`

## Dev Access (optional)

- `.env.staging`
- Production-Hosts: none
EOF
SUBSRC="$ROOT/subsrc"; mkdir -p "$SUBSRC"
(cd "$SUBSRC" && git init -q && printf 'x\n' > README && git add README && git -c user.name=t -c user.email=t@t commit -q -m s)
(cd "$P" && git init -q && git add .gitignore .env.example test/fixtures/cert.pem \
  && git -c protocol.file.allow=always submodule add -q "$SUBSRC" lib >/dev/null 2>&1 \
  && git -c user.name=t -c user.email=t@t commit -q -m init \
  && git worktree add -q "$WT" -b wt 2>/dev/null) || { echo "FATAL: fixture git setup failed"; exit 2; }
rm -f "$P/test/fixtures/cert.pem"   # a tracked secret file deleted in the working tree (R2-5)
printf 'SUB_TOKEN=%s\n' "$C_SUB" > "$P/lib/.env"
mkdir -p "$P/services/api"; (cd "$P/services/api" && git init -q)
printf 'SVC_TOKEN=%s\n' "$C_NESTREPO" > "$P/services/api/.env"
printf 'WT_SECRET=%s\n' "$C_WT" > "$WT/.env.local"
# a dev file whose value names a production host: the guard denies its Read, so its values are masked (review R1-2)
C_TRIP="cnryTrip9Ww2"; P2="$ROOT/trip"; mkdir -p "$P2/.claude/project"
printf '# craft:dev-access environment=staging hosts=staging.example.test\nDATABASE_URL=mysql://u:%s@db.prod.example.test/x\n' \
  "$C_TRIP" > "$P2/.env.staging"
printf '.env.staging\n' > "$P2/.gitignore"
printf '# Rules\n\n## Dev Access (optional)\n\n- `.env.staging`\n- Production-Hosts: db.prod.example.test\n' > "$P2/.claude/project/rules.md"
(cd "$P2" && git init -q && git add .gitignore && git -c user.name=t -c user.email=t@t commit -q -m init)
# a glob declaration names no dev file: every .env.* stays a secret
C_GLOB="cnryProdG1ob"; P3="$ROOT/glob"; mkdir -p "$P3/.claude/project"
printf 'PROD_PASSWORD=%s\n' "$C_GLOB" > "$P3/.env.production"
printf '# Rules\n\n## Dev Access (optional)\n\n- `.env.*`\n- Production-Hosts: none\n' > "$P3/.claude/project/rules.md"
(cd "$P3" && git init -q)
# a project outside git: os.walk finds its files
C_NOGIT="cnryNoGit5Yy"; P4="$ROOT/nogit"; mkdir -p "$P4/deep/er"
printf 'DB_PASSWORD=%s\n' "$C_NOGIT" > "$P4/deep/er/.env"
EMPTY="$ROOT/empty"; mkdir -p "$EMPTY"; (cd "$EMPTY" && git init -q)
NOPY="$ROOT/nopy"; mkdir -p "$NOPY"; for t in cat dirname; do ln -s "$(command -v "$t")" "$NOPY/$t"; done
ALL_CANARIES="$C_DB $C_TOK $C_SPC $C_TAB $C_PEMENV $C_PEMESC $C_RAND $C_URL $C_LONG $C_LONGER $C_BOTH $C_PEM $C_NEST
$C_WT $C_DEV $C_CRLF $C_BARE $C_NESTDEV $C_TRIP $C_GLOB $C_NOGIT $C_SAMPLE $C_JWT $C_GHTOK $C_SENTRY $C_GCP $C_FIRE
$C_UNC $C_PAD $C_CONF $C_NESTREPO $C_SUB Cnry.2024 cnryAbc12 cnryQuoted9 cnrypgpass1 cnrydbpass2 cnrydbpw3x"

# ev TOOL RESPONSE_JSON [CWD] — a PostToolUse event
ev() {
  python3 -c 'import json, sys
print(json.dumps({"hook_event_name": "PostToolUse", "tool_name": sys.argv[1], "cwd": sys.argv[3],
                  "tool_input": {}, "tool_response": json.loads(sys.argv[2])}))' "$1" "$2" "${3:-$P}"
}
bash_resp() { python3 -c 'import json, sys
print(json.dumps({"stdout": sys.argv[1], "stderr": "", "interrupted": False, "isImage": False, "noOutputExpected": False}))' "$1"; }
read_resp() { python3 -c 'import json, sys
print(json.dumps({"type": "text", "file": {"filePath": "/x/log.txt", "content": sys.argv[1], "numLines": 3, "startLine": 1, "totalLines": 3}}))' "$1"; }
grep_resp() { python3 -c 'import json, sys
print(json.dumps({"mode": "content", "numFiles": 0, "filenames": [], "content": sys.argv[1], "numLines": 1, "totalLines": 1}))' "$1"; }
mcp_resp() { python3 -c 'import json, sys
print(json.dumps([{"type": "text", "text": sys.argv[1]}]))' "$1"; }

# run_hook SHELL HOOKDIR EVENT [PROJECT] [PATH] — sets OUT, ERR, RC
run_hook() {
  local sh="$1" hd="$2" input="$3" proj="${4:-$P}" path="${5:-$PATH}"
  OUT="$(printf '%s' "$input" | (cd "$proj" && PATH="$path" CLAUDE_PROJECT_DIR="$proj" "$sh" "$hd/secrets-mask.sh" 2>"$ROOT/err"))"
  RC=$?; ERR="$(cat "$ROOT/err")"
}

# judge EVENT OUT EXPECT — EXPECT: none | withheld | "masked:K1=V1,K2=V2" (each canary V replaced by ‹masked:K›)
# plus "keep:V,…" values that must stay. Prints nothing and returns 0 when the output is right, else a reason.
judge() {
  python3 - "$1" "$2" "$3" "$ALL_CANARIES" <<'PY'
import json, sys
out, expect, canaries = sys.argv[2], sys.argv[3], sys.argv[4].split()
def fail(m):
    print(m); sys.exit(1)
if expect == "none":
    if out.strip():
        fail("printed output without a hit: " + out[:120])
    sys.exit(0)
resp = json.loads(sys.argv[1])["tool_response"]
try:
    new = json.loads(out)["hookSpecificOutput"]
except Exception:
    fail("no hookSpecificOutput: " + out[:120])
if new.get("hookEventName") != "PostToolUse" or "updatedToolOutput" not in new:
    fail("not a PostToolUse updatedToolOutput")
new = new["updatedToolOutput"]
def same_shape(a, b, path="$"):
    if type(a) is not type(b):
        fail("shape changed at " + path)
    if isinstance(a, dict):
        if set(a) != set(b):
            fail("keys changed at " + path)
        for k in a:
            same_shape(a[k], b[k], path + "." + k)
    elif isinstance(a, list):
        if len(a) != len(b):
            fail("list length changed at " + path)
        for i, (x, y) in enumerate(zip(a, b)):
            same_shape(x, y, path + "[%d]" % i)
    elif not isinstance(a, str) and a != b:
        fail("non-string value changed at " + path)
same_shape(resp, new)
text = json.dumps(new, ensure_ascii=False)
parts = dict(p.split("=", 1) for p in expect.split(";") if "=" in p)
keep = [v for v in parts.get("keep", "").split(",") if v]
for c in canaries:
    if c in text and c not in keep:
        fail("canary still in the output: " + c)
if expect.startswith("withheld"):
    if "output withheld by the CRAFT secrets mask" not in text:
        fail("no withholding notice")
    if isinstance(resp, dict) and isinstance(resp.get("file"), dict) and \
            new["file"].get("filePath") != resp["file"].get("filePath"):
        fail("filePath not kept while withholding")
    sys.exit(0)
pairs = [p.split(":", 1) for p in parts.get("masked", "").split(",") if p]
pairs.sort(key=lambda kv: len(kv[1]), reverse=True)
def expected(x):
    if isinstance(x, str):
        for k, v in pairs:
            x = x.replace(v, "\u2039masked:" + k + "\u203a")
        return x
    if isinstance(x, list):
        return [expected(y) for y in x]
    if isinstance(x, dict):
        return {k: expected(y) for k, y in x.items()}
    return x
if new != expected(resp):
    fail("the output is not the input with exactly these values masked: " + text[:160])
PY
}

# case_ LABEL EXPECT EVENT [PROJECT] [PATH] — under both shells
case_() {
  local label="$1" want="$2" input="$3" proj="${4:-$P}" path="${5:-$PATH}" sh why
  for sh in "$BASH_NOW" "$OLD_BASH"; do
    run_hook "$sh" "$REPO_ROOT/hooks" "$input" "$proj" "$path"
    why="$(judge "$input" "$OUT" "$want")"
    if [[ $RC -ne 0 ]]; then why="exit $RC"; fi
    if [[ -n "$ERR" ]]; then why="stderr: ${ERR:0:120}"; fi
    if [[ -z "$why" ]]; then ok "[${sh##*/} ${sh%/*}] $label"; else bad "[$sh] $label — $why"; fi
  done
}

echo "== masking, in every captured shape"
case_ "Bash stdout: quoted, export + comment, single quotes, KEY = value, a tab before #" \
  "masked=DB_PASSWORD:$C_DB,API_TOKEN:$C_TOK,QUOTED_SECRET:$C_QUO,SPACED_KEY:$C_SPC,TAB_TOKEN:$C_TAB" \
  "$(ev Bash "$(bash_resp "db=$C_DB tok=$C_TOK q=$C_QUO s=$C_SPC t=$C_TAB end")")"
case_ "an escaped quote inside double quotes is masked as the program prints it" "masked=ESC_PASSWORD:$C_ESC" \
  "$(ev Bash "$(bash_resp "pw=$C_ESC")")"
case_ "a private key inside .env: multi-line and \\n-escaped body lines (review R1-3)" \
  "masked=PRIVATE_KEY:$C_PEMENV,SIGNING_KEY:$C_PEMESC" \
  "$(ev Bash "$(bash_resp "body $C_PEMENV and $C_PEMESC")")"
case_ "a private key in a single-quoted JSON value and an unquoted \\n value (GCP, Firebase — review R2-3)" \
  "masked=GCP_CREDENTIALS_JSON:$C_GCP,FIREBASE_KEY:$C_FIRE" "$(ev Bash "$(bash_resp "g=$C_GCP f=$C_FIRE")")"
case_ "a JWT is masked wherever it stands" "masked=SESSION_SAMPLE:$C_JWT" "$(ev Bash "$(bash_resp "s=$C_JWT")")"
case_ "URL userinfo: a token as user, a Sentry DSN key, a password with an unencoded @ (review R2-2)" \
  "masked=GIT_AUTH_URL:$C_GHTOK,SENTRY_DSN:$C_SENTRY,PG_URL:$C_ATPW" \
  "$(ev Bash "$(bash_resp "https://$C_GHTOK@github.com dsn=https://$C_SENTRY@o1 pg://app:$C_ATPW@db")")"
case_ "a secret starting with / is no path (review R2-10)" "masked=SLASH_SECRET:$C_SLASH" \
  "$(ev Bash "$(bash_resp "s=$C_SLASH")")"
case_ "an unclosed quote does not swallow the lines after it (review R2-7)" "masked=UNC_PASSWORD:$C_UNC" \
  "$(ev Bash "$(bash_resp "u=$C_UNC")")"
case_ "a bare base64 value with = padding (review R2-9)" "masked=app.key:$C_PAD" "$(ev Bash "$(bash_resp "k=$C_PAD")")"
case_ "a project pattern whose * crosses / (config/secrets*) reaches the mask (review R2-11)" \
  "masked=PROD_CONF_TOKEN:$C_CONF" "$(ev Bash "$(bash_resp "c=$C_CONF")")"
case_ "a submodule's and a nested repository's .env are found (review R2-4)" \
  "masked=SUB_TOKEN:$C_SUB,SVC_TOKEN:$C_NESTREPO" "$(ev Bash "$(bash_resp "a=$C_SUB b=$C_NESTREPO")")"
case_ "a random value under a harmless name is masked (20+ chars, upper, lower and digits, high entropy)" \
  "masked=APP_ID:$C_RAND" "$(ev Bash "$(bash_resp "id=$C_RAND")")"
case_ "the password of a URL is masked, its host stays" "masked=DATABASE_URL:$C_URL" \
  "$(ev Bash "$(bash_resp "dsn=mysql://app:$C_URL@db.example.test/app")")"
case_ "Read content: a PEM line masked by the file's name, filePath and counts kept" \
  "masked=server.key:$C_PEM" "$(ev Read "$(read_resp "line one
key $C_PEM
line three")")"
case_ "a bare one-line value (master.key) is masked by the file's name (review R1-6)" "masked=master.key:$C_BARE" \
  "$(ev Bash "$(bash_resp "key=$C_BARE")")"
case_ "Grep content: a nested .env's value masked" "masked=NESTED_SECRET:$C_NEST" \
  "$(ev Grep "$(grep_resp "app/x.log:2:$C_NEST")")"
case_ "a CRLF .env's value masked" "masked=CRLF_TOKEN:$C_CRLF" "$(ev Bash "$(bash_resp "c=$C_CRLF")")"
case_ "MCP content blocks: a worktree's .env.local value masked" "masked=WT_SECRET:$C_WT" \
  "$(ev mcp__demo__run "$(mcp_resp "printed $C_WT")")"
case_ "a failed call's string response is masked as a string" "masked=DB_PASSWORD:$C_DB" \
  "$(ev Bash "\"Error: connect failed with $C_DB\"")"
case_ "longest first: a value that extends another gets its own key" \
  "masked=LONGER_TOKEN:$C_LONGER,LONG_TOKEN:$C_LONG" "$(ev Bash "$(bash_resp "a=$C_LONGER b=$C_LONG")")"
case_ "a value also in a real secret file is masked, the dev file's own value stays" \
  "masked=SHARED_PASSWORD:$C_BOTH;keep=$C_DEV" "$(ev Bash "$(bash_resp "s=$C_BOTH d=$C_DEV")")"
case_ "a nested file with the dev file's name is no dev file: masked (review R1-2)" "masked=STAGING_PASS:$C_NESTDEV" \
  "$(ev Bash "$(bash_resp "n=$C_NESTDEV")")"
case_ "a dev file the guard denies (Production-Hosts tripwire) is masked" "masked=DATABASE_URL:$C_TRIP" \
  "$(ev Bash "$(bash_resp "u=$C_TRIP")" "$P2")" "$P2"
case_ "a glob dev declaration frees no file: .env.production masked" "masked=PROD_PASSWORD:$C_GLOB" \
  "$(ev Bash "$(bash_resp "p=$C_GLOB")" "$P3")" "$P3"
case_ "a project outside git (os.walk) masks too" "masked=DB_PASSWORD:$C_NOGIT" \
  "$(ev Bash "$(bash_resp "p=$C_NOGIT")" "$P4")" "$P4"

echo "== what stays"
case_ "no hit: no output at all" none "$(ev Bash "$(bash_resp "nothing secret here")")"
case_ "harmless values (production, 127.0.0.1, a URL without credentials, a word, a path) stay — in a filePath too" none \
  "$(ev Read "$(python3 -c 'import json; print(json.dumps({"type": "text", "file": {"filePath": "/p/config/database.php",
  "content": "env=production host=127.0.0.1 url=http://localhost:8000 driver=database key=/etc/ssl/private/server.pem",
  "numLines": 1, "startLine": 1, "totalLines": 1}}))')")"
case_ "the dev file (declared, passing the guard's checks) is not masked" none "$(ev Read "$(read_resp "STAGING_PASS=$C_DEV")")"
case_ "a .env.example value is not masked, nor a secret-named value it publishes" none \
  "$(ev Bash "$(bash_resp "demo=$C_EX jwt=changeme-public-1")")"
case_ "ordinary values stay: hosts, buckets, image tags, versions, names, drivers, TTLs, a key file path, a \${VAR} (review R2-1)" none \
  "$(ev Bash "$(bash_resp "cache01.internal.example.net mydb-instance-1.c9akciq32.eu-central-1.rds.amazonaws.com acme-prod-assets-2024 registry.example.com/team/app:1.2.3 2024.11.3-build17 Jane Exampleperson database 31536000 config/keys/private.pem \${PUSHER_APP_KEY} germanqwertz myapp_cache_")")"
case_ "under a secret name a dotted, host-like or single-quoted \$ value is masked (review R3-1)" \
  "masked=MAIL_PASSWORD:Cnry.2024,SENDGRID_API_KEY:SG.cnryAbc12.cnryDef34xyz,DB_PASS_Q:\$cnryQuoted9" \
  "$(ev Bash "$(bash_resp "m=Cnry.2024 s=SG.cnryAbc12.cnryDef34xyz q=\$cnryQuoted9")")"
case_ "glued, camelCase and numbered names keep the name rule (review R3-2)" \
  "masked=PGPASSWORD:cnrypgpass1,dbPassword:cnrydbpass2,DB_PASSWORD2:cnrydbpw3x" \
  "$(ev Bash "$(bash_resp "a=cnrypgpass1 b=cnrydbpass2 c=cnrydbpw3x")")"
case_ "a starter .env with only an empty KEY= masks no text (review R3-3)" none \
  "$(ev Bash "$(bash_resp "set OPENAI_API_KEY=sk-your-key-here in the README")")"
case_ "an untracked .env.sample publishes nothing: its value stays masked (review R2-13)" "masked=SAMPLE_TOKEN:$C_SAMPLE" \
  "$(ev Bash "$(bash_resp "s=$C_SAMPLE")")"
case_ "a tracked secret file deleted in the working tree is no doubt (review R2-5)" none \
  "$(ev Bash "$(bash_resp "plain build output line")")"
case_ "values under 8 characters are not masked" none "$(ev Bash "$(bash_resp "short=abc1234 port=3306")")"
case_ "a dangling secret-file symlink is no doubt (review R1-7)" none "$(ev Bash "$(bash_resp "hello world output")")"
case_ "a project without secret files prints nothing" none "$(ev Bash "$(bash_resp "db=$C_DB")" "$EMPTY")" "$EMPTY"
case_ "an output without a string of 8 characters is not searched" none "$(ev Bash "$(bash_resp "ok")")"

echo "== unreadable means no value (review R2-8)"
chmod 000 "$P/.env"
case_ "an unreadable secret file adds no value and withholds nothing" none \
  "$(ev Bash "$(bash_resp "plain build output line")")"
chmod 600 "$P/.env"
chmod 000 "$P/locked"
case_ "an unreadable directory (a docker volume) withholds nothing; the other files still mask" "masked=DB_PASSWORD:$C_DB" \
  "$(ev Bash "$(bash_resp "db=$C_DB")")"
chmod 700 "$P/locked"

echo "== fail-closed"
export CRAFT_MASK_FORCE_DOUBT=1
case_ "doubt withholds the output, its shape kept" withheld "$(ev Bash "$(bash_resp "db=$C_DB")")"
case_ "  … in a Read too (filePath kept)" withheld "$(ev Read "$(read_resp "harmless output")")"
IMG="$(python3 -c 'import json; print(json.dumps({"hook_event_name": "PostToolUse", "tool_name": "mcp__demo__shot", "tool_input": {},
  "tool_response": [{"type": "text", "text": "a caption long enough"}, {"type": "image", "data": "iVBORw0KGgoAAAANSUhEUgAAAAE", "mimeType": "image/png"}]}))')"
run_hook bash "$REPO_ROOT/hooks" "$IMG"
python3 -c 'import json, sys
r = json.loads(sys.argv[1])["hookSpecificOutput"]["updatedToolOutput"]
assert "withheld" in r[0]["text"] and r[1] == {"type": "image", "data": "iVBORw0KGgoAAAANSUhEUgAAAAE", "mimeType": "image/png"}' "$OUT" 2>/dev/null \
  && ok "withholding keeps an image block unchanged (review R2-14)" || bad "withholding changed an image block: $OUT"
unset CRAFT_MASK_FORCE_DOUBT
case_ "no python3 on PATH: nothing printed (the PreToolUse guard denies every guarded call)" none \
  "$(ev Bash "$(bash_resp "db=$C_DB")")" "$P" "$NOPY"
case_ "an event that is no JSON: nothing printed" none "not json"

echo "== time bounds"
python3 - "$P/big" <<'PY'
import os, sys
for i in range(100):
    d = os.path.join(sys.argv[1], "m%d" % i); os.makedirs(d)
    for j in range(100):
        open(os.path.join(d, "f%d.php" % j), "w").write("x")
PY
BIG="$(python3 -c 'import json, sys
print(json.dumps({"hook_event_name": "PostToolUse", "tool_name": "Bash", "cwd": sys.argv[1], "tool_input": {},
  "tool_response": {"stdout": "lorem ipsum dolor " * 60000 + sys.argv[2], "stderr": "", "interrupted": False, "isImage": False}}))' "$P" "$C_DB")"
t0="$(python3 -c 'import time; print(time.time())')"
run_hook bash "$REPO_ROOT/hooks" "$BIG"
el="$(python3 -c "import time; print('%.2f' % (time.time() - $t0))")"
masked=no; [[ "$OUT" == *'masked:DB_PASSWORD'* && "$OUT" != *"$C_DB"* ]] && masked=yes
python3 -c "import sys; sys.exit(0 if float('$el') < 3.0 else 1)" && [[ $masked == yes ]] \
  && ok "a 1 MB output over 10,000 files: masked in ${el}s (bound 3s)" || bad "1 MB / 10,000 files: ${el}s, masked=$masked"

echo "== pins"
python3 - "$HOOKS_JSON" <<'PY' && ok "hooks.json: one PostToolUse entry, matcher .*, the quoted secrets-mask.sh command" \
  || bad "hooks.json does not register secrets-mask.sh as its own PostToolUse entry for every tool"
import json, sys
h = json.load(open(sys.argv[1]))["hooks"]["PostToolUse"]
hits = [e for e in h for x in e["hooks"] if "secrets-mask.sh" in x.get("command", "")]
assert len(hits) == 1 and hits[0]["matcher"] == ".*"
assert hits[0]["hooks"][0]["command"] == 'bash "${CLAUDE_PLUGIN_ROOT}/hooks/secrets-mask.sh"'
PY
grep -qxF 'exec "${BASH:-bash}" "$(dirname "$0")/secrets-guard.sh" --mask' "$REPO_ROOT/hooks/secrets-mask.sh" \
  && ok "secrets-mask.sh runs secrets-guard.sh --mask (the guard stays the one definition)" \
  || bad "secrets-mask.sh does not run secrets-guard.sh --mask"

echo "== mutated copies go red"
# mutant LABEL PYTHON-REPLACEMENT(old) (new) EXPECT EVENT — the case must FAIL against the mutated guard
mutant() {
  local label="$1" old="$2" new="$3" want="$4" input="$5" proj="${6:-$P}" M why
  M="$ROOT/mut-$PASS-$FAIL"; mkdir -p "$M/hooks" "$M/scripts"
  cp "$REPO_ROOT/hooks/secrets-mask.sh" "$REPO_ROOT/hooks/secrets-guard.sh" "$M/hooks/"
  cp "$REPO_ROOT/scripts/example-regions.sh" "$M/scripts/"
  python3 - "$M/hooks/secrets-guard.sh" "$old" "$new" <<'PY' || { bad "mutation not applied: $label"; return; }
import sys
p, old, new = sys.argv[1:4]; s = open(p).read()
assert s.count(old) == 1, old
open(p, "w").write(s.replace(old, new))
PY
  run_hook bash "$M/hooks" "$input" "$proj"
  why="$(judge "$input" "$OUT" "$want")"
  [[ -n "$why" ]] && ok "RED as it must: $label" || bad "did not go red: $label"
}
mutant "minimum length lowered to 4" "MASK_MIN = 8" "MASK_MIN = 4" none \
  "$(ev Bash "$(bash_resp "short=abc1234")")"
mutant "a value by its length alone (no name or randomness test)" \
  "if named or looks_random(v):" "if True:" none \
  "$(ev Bash "$(bash_resp "driver=database env=production")")"
mutant "the dev file matched by name anywhere (no dev_checks)" "        dev_checks(judge, *df)
        return True" "        return True" "masked=DATABASE_URL:$C_TRIP" \
  "$(ev Bash "$(bash_resp "u=$C_TRIP")" "$P2")" "$P2"
mutant "dev file no longer left out" 'elif judge.classify(p) and not dev_trusted(judge, p):' 'elif judge.classify(p):' none \
  "$(ev Read "$(read_resp "STAGING_PASS=$C_DEV")")"
mutant "shortest value first" "key=len, reverse=True)" "key=len)" "masked=LONGER_TOKEN:$C_LONGER,LONG_TOKEN:$C_LONG" \
  "$(ev Bash "$(bash_resp "a=$C_LONGER b=$C_LONG")")"
export CRAFT_MASK_FORCE_DOUBT=1
mutant "doubt no longer withholds" 'mask_emit(mask_walk(resp, lambda t: note, keep=True))' 'return' withheld \
  "$(ev Bash "$(bash_resp "db=$C_DB")")"
unset CRAFT_MASK_FORCE_DOUBT
mutant "the name rule by substring again (KEYBOARD_LAYOUT=germanqwertz masked)" \
  "and any(x in NAME_PARTS or x.endswith(NAME_ENDS) for x in parts)" "and any(n in key.upper() for n in NAME_PARTS)" none \
  "$(ev Bash "$(bash_resp "layout=germanqwertz")")"
# a repository's core.fsmonitor program must not run: the guard's probe flags (slice-106; review R2-6)
FSM="$ROOT/fsm"; mkdir -p "$FSM"; (cd "$FSM" && git init -q)
printf 'FSM_TOKEN=cnryFsmTok7Uu\n' > "$FSM/.env"
printf '#!/bin/sh\ntouch "%s/fsm-ran"\nexit 1\n' "$ROOT" > "$ROOT/fsm-hook.sh"; chmod +x "$ROOT/fsm-hook.sh"
git -C "$FSM" config core.fsmonitor "$ROOT/fsm-hook.sh"
run_hook bash "$REPO_ROOT/hooks" "$(ev Bash "$(bash_resp "plain output line")" "$FSM")" "$FSM"
[[ ! -e "$ROOT/fsm-ran" ]] && ok "a repository's core.fsmonitor program does not run (review R2-6)" \
  || bad "the mask ran the repository's core.fsmonitor program"
M="$ROOT/mut-fsm"; mkdir -p "$M/hooks" "$M/scripts"
cp "$REPO_ROOT/hooks/secrets-mask.sh" "$REPO_ROOT/hooks/secrets-guard.sh" "$M/hooks/"
cp "$REPO_ROOT/scripts/example-regions.sh" "$M/scripts/"
python3 - "$M/hooks/secrets-guard.sh" <<'PY2'
import sys
p = sys.argv[1]; s = open(p).read()
old = '"git", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null",\n                            "-C", root, "ls-files"'
assert s.count(old) == 1
open(p, "w").write(s.replace(old, '"git", "-C", root, "ls-files"'))
PY2
run_hook bash "$M/hooks" "$(ev Bash "$(bash_resp "plain output line")" "$FSM")" "$FSM"
[[ -e "$ROOT/fsm-ran" ]] && ok "RED as it must: git without the guard's probe flags (the fsmonitor program ran)" \
  || bad "did not go red: git without the guard's probe flags (premise: fsmonitor did not run)"
mutant "no recursion into submodules and nested repositories" \
  "if (nested or rel in subs) and" "if False and" "masked=SUB_TOKEN:$C_SUB,SVC_TOKEN:$C_NESTREPO" \
  "$(ev Bash "$(bash_resp "a=$C_SUB b=$C_NESTREPO")")"

echo
echo "RESULT: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
