#!/usr/bin/env bash
# visual-form-login.sh — log a browser session of the visual check in through the page's own form (slice-121, D44 →
# Login), with the project's public, local seed account a plan's `- login :: form …` line names. The one form login of
# all three browser entries: scripts/visual-measure.sh, and scripts/visual-browser.sh for the ui-checker and the demo.
#
# ONE LOGIN PER SESSION: a call whose session already runs and is logged in answers `ok` at once. The session running is
# agent-browser's answer (`session list`); that its login ended well is the word `done` in <cwd>/<session>.login, whose
# lock also lets a second call wait for the first one's login (review R1-2). Anything less than both logs in anew.
#
# USAGE ----------------------------------------------------------------------
#   visual-form-login.sh --project <root> <plan> -- <agent-browser's global flags>
#       Run by those two helpers, never by hand. The flags are the caller's own, unchanged: a launch setting that
#       differs between two calls — the action policy too — restarts the browser on a blank page and the login is gone
#       (probed on 0.41.0). Only --config, --action-policy, --session craft-…, --input-mode <value>, --headed and
#       --json are taken; anything else (--restore, --profile, --cdp …) is a usage error. Environment and working
#       directory are the caller's too.
#
#       The line comes from the plan through `visual-measure.sh --login --with-password`, the one reading of the
#       grammar. Then, in this order:
#         1. the origin — nothing runs before it holds: the seed file lies inside the project, is tracked by git, is no
#            secret file (hooks/secrets-guard.sh judges it as a Read; ask and doubt refuse), holds user and password
#            word for word (not as a part of a longer word), and the login URL's host is local: localhost,
#            *.localhost, 127.0.0.1, ::1 or *.test
#         2. the user's deny / ask rules on every call to come (permission-rule-match.sh), as it runs and as a rule
#            names it; doubt refuses
#         3. open the login page; a marker it already shows proves nothing → refused; the host the page really has
#            (a redirect) must be local as well
#            — read again before the password
#         4. fill both fields, submit (Enter in the password field, or a click on `submit`), wait for the marker
#         5. `check-text`: open the block's first page and wait for the marker there too — a login that does not hold for
#            the page to be judged (another host, a cookie path) would show it logged out (review R1-1)
#       A login that is not `ok` closes the session again, so no caller goes on in a half-logged-in one.
#
# OUTPUT (stdout) — never the password, never the page's text:
#   LOGIN=ok                exit 0
#   LOGIN=refused REASON=   exit 4, nothing typed: login_line:<none|restore|malformed…> · seed_outside_project ·
#                           seed_missing · seed_untracked · seed_secret_file · seed_lacks_user · seed_lacks_password ·
#                           host_not_local:<host> · rule:<rule> · marker_shown_logged_out
#   LOGIN=failed REASON=    exit 5: session_list_unreadable · page_unreachable · url_unreadable · user_field · password_field · submit ·
#                           marker_not_shown (a wrong password reads here) · first_page · marker_not_on_first_page
#   Usage errors: exit 2.
#
# KNOWN LIMITS: a password the seed holds only as a hash is refused; one step, one form — no second factor, no SSO.
# The seed is read as it stands in the working tree: a value that is only a local, uncommitted edit of the tracked file
# counts as public (review R1-3). Where the form sends the values is not judged: a local login page that posts to
# another host sends them there (review R1-4). With `check-url` the marker is judged after the login only: a page that
# shows its login view at its own URL is not noticed — `check-text` notices it on the first page.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() { echo "usage: visual-form-login.sh --project <root> <plan> -- <agent-browser's global flags>" >&2; exit 2; }
[[ "${1:-}" == --project && -d "${2:-}" && -f "${3:-}" && "${4:-}" == -- ]] || usage
PROJECT="$(cd "$2" && pwd -P)"
PLAN="$3"
shift 4

SESSION=""
flags=("$@")
while [[ $# -gt 0 ]]; do
  case "$1" in
    --config|--action-policy|--input-mode) [[ -n "${2:-}" ]] || usage; shift 2 ;;
    --session) [[ "${2:-}" == craft-* ]] || usage; SESSION="$2"; shift 2 ;;
    --headed|--json) shift ;;
    *) usage ;;
  esac
done
[[ -n "$SESSION" ]] || usage

line="$(bash "$SCRIPT_DIR/visual-measure.sh" --login --with-password --project "$PROJECT" "$PLAN" 2>/dev/null)"

exec python3 - "$SCRIPT_DIR" "$PROJECT" "$line" "${flags[@]}" <<'PY'
import fcntl, json, os, re, shlex, signal, subprocess, sys, urllib.parse
from concurrent.futures import ThreadPoolExecutor

script_dir, project, line = sys.argv[1:4]
flags = [f for f in sys.argv[4:] if f != "--json"]
MATCHER = os.path.join(script_dir, "permission-rule-match.sh")
GUARD = os.path.join(os.path.dirname(script_dir), "hooks", "secrets-guard.sh")
LOGGED_OUT_MS, CALL_TIMEOUT = 3000, 60
MARKER_MS = int(os.environ.get("CRAFT_TEST_VISUAL_FORM_LOGIN_MARKER_MS") or 15000)   # the override is the harness's

def end(state, reason=None):
    print("LOGIN=" + state)
    if reason:
        print("REASON=" + re.sub(r"[\r\n]+", " ", reason))
    sys.exit({"ok": 0, "refused": 4}.get(state, 5))

f = dict(l.partition("=")[::2] for l in line.splitlines())
if f.get("LOGIN") != "form":
    end("refused", "login_line:" + (f.get("REASON") or f.get("LOGIN") or "unreadable"))
url, user, password, check, value = (f[k] for k in ("LOGIN_FORM_URL", "LOGIN_USER", "LOGIN_PASSWORD", "LOGIN_CHECK", "LOGIN_VALUE"))

# --- 1. the origin: a public, local seed account, or nothing is typed (D44) ----------------------
def host_of(u):
    try:
        return (urllib.parse.urlsplit(u).hostname or "").lower().rstrip(".")
    except ValueError:
        return ""

def local(h):
    return h in ("localhost", "127.0.0.1", "::1") or h.endswith((".localhost", ".test"))

seed = os.path.realpath(os.path.join(project, f["LOGIN_SEED"]))
if os.path.commonpath([seed, project]) != project or seed == project:
    end("refused", "seed_outside_project")
if not os.path.isfile(seed):
    end("refused", "seed_missing")
if subprocess.run(["git", "-C", os.path.dirname(seed), "ls-files", "--error-unmatch", "--", os.path.basename(seed)],
                  capture_output=True, env=dict(os.environ, GIT_LITERAL_PATHSPECS="1")).returncode != 0:
    end("refused", "seed_untracked")
event = {"hook_event_name": "PreToolUse", "tool_name": "Read", "session_id": "craft-visual-form-login",
         "tool_input": {"file_path": seed}, "cwd": project}
try:
    g = subprocess.run(["bash", GUARD], input=json.dumps(event).encode(), capture_output=True, timeout=20,
                       env=dict(os.environ, CLAUDE_PROJECT_DIR=project))
    allowed = g.returncode == 0 and not g.stdout.strip()
except Exception:
    allowed = False
if not allowed:
    end("refused", "seed_secret_file")
with open(seed, encoding="utf-8", errors="replace") as fh:
    text = fh.read()
for what, v in (("user", user), ("password", password)):
    if not re.search(r"(?<!\w)%s(?!\w)" % re.escape(v), text):
        end("refused", "seed_lacks_" + what)
if not local(host_of(url)):
    end("refused", "host_not_local:" + host_of(url))

# --- 2. the user's rules on every call, before the first one -------------------------------------
def wait_for(ms):
    return ["wait", "--" + check, value, "--timeout", str(ms)]

OPEN, GET_URL, CLOSE = ["open", url], ["get", "url"], ["close"]
FILL_USER, FILL_PASSWORD = ["fill", f["LOGIN_USER_FIELD"], user], ["fill", f["LOGIN_PASSWORD_FIELD"], password]
LIST, FIRST = ["session", "list"], ["open", f["LOGIN_URL"]]
SUBMIT = ["click", f["LOGIN_SUBMIT"]] if f.get("LOGIN_SUBMIT") else ["press", "Enter"]
def judged(words):   # None: no rule applies; else why
    try:
        out = subprocess.run(["bash", MATCHER, "--project", project, "--command", " ".join(map(shlex.quote, words))],
                             capture_output=True, text=True, timeout=60).stdout
    except Exception:
        out = ""
    m = dict(l.partition("=")[::2] for l in reversed(out.splitlines()))
    return None if m.get("MATCH") == "no" else (m.get("RULE") or m.get("REASON") or "matcher_failed").replace(password, "***")

calls = (OPEN, wait_for(LOGGED_OUT_MS), GET_URL, FILL_USER, FILL_PASSWORD, SUBMIT, wait_for(MARKER_MS), CLOSE, LIST) + ((FIRST,) if check == "text" else ())
with ThreadPoolExecutor(4) as pool:   # independent, read-only questions: asked side by side
    for why in pool.map(judged, [["agent-browser"] + pre + c for c in calls for pre in (flags, [])]):
        if why:
            end("refused", "rule:" + why)

# --- 3. and 4. the login ---------------------------------------------------------------------------
def ab(call):
    try:
        p = subprocess.run(["agent-browser"] + flags + ["--json"] + call, stdin=subprocess.DEVNULL,
                           capture_output=True, text=True, timeout=CALL_TIMEOUT)
    except Exception:
        return False, {}
    for l in reversed(p.stdout.strip().splitlines()):
        try:
            j = json.loads(l)
        except ValueError:
            continue
        if isinstance(j, dict) and "success" in j:
            return bool(j["success"]) and p.returncode == 0, (j.get("data") or {})
    return False, {}

def give_up(state, reason):
    ab(CLOSE)
    end(state, reason)

def interrupted(*_):
    ab(CLOSE)
    sys.exit(143)
signal.signal(signal.SIGTERM, interrupted)
signal.signal(signal.SIGINT, interrupted)

def judge_host():
    ok, data = ab(GET_URL)
    if not ok or not data.get("url"):
        give_up("failed", "url_unreadable")
    if not local(host_of(data["url"])):
        give_up("refused", "host_not_local:" + host_of(data["url"]))

session = flags[flags.index("--session") + 1]
mark = open(session + ".login", "a+")
fcntl.flock(mark, fcntl.LOCK_EX)   # held until this process ends, however it ends
mark.seek(0)
finished = mark.read() == "done"
ok, data = ab(LIST)
if not ok:
    end("failed", "session_list_unreadable")
if session in (data.get("sessions") or []):
    if finished:
        end("ok")
    ab(CLOSE)   # a login that was cut off, or a session that never logged in
mark.truncate(0)

if not ab(OPEN)[0]:
    give_up("failed", "page_unreachable")
if ab(wait_for(LOGGED_OUT_MS))[0]:
    give_up("refused", "marker_shown_logged_out")
judge_host()   # after the wait: a page that redirects by script has done so by now
if not ab(FILL_USER)[0]:
    give_up("failed", "user_field")
judge_host()
for call, why in ((FILL_PASSWORD, "password_field"), (SUBMIT, "submit"), (wait_for(MARKER_MS), "marker_not_shown")):
    if not ab(call)[0]:
        give_up("failed", why)
if check == "text":
    if not ab(FIRST)[0]:
        give_up("failed", "first_page")
    if not ab(wait_for(MARKER_MS))[0]:
        give_up("failed", "marker_not_on_first_page")
mark.write("done")
mark.flush()
end("ok")
PY
