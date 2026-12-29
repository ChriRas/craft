#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# visual-measure.sh — the measurable half of the per-slice browser check (D44, epic-009 entry `visual-measure`).
#
# WHY ------------------------------------------------------------------------
# Every check by command can be green while the page a slice changed is wider than its screen or a table runs
# out of its container (easyBeleg epic-003 / epic-010, roadmap F10). This helper measures what can be measured
# — horizontal overflow per width and mode, with a screenshot each — and writes it into the slice plan as
# evidence. Judging the rest (readable, aligned, matching a design reference) is the `ui-checker` agent's; when
# the check runs is its callers' (`/craft:test` 5a, the slice-builder). A check that cannot run says why and
# never passes.
#
# WHAT -----------------------------------------------------------------------
#   visual-measure.sh --project <root> <slice-plan>
#
# The block, inside the plan's `## Test Strategy` (a single-line marker, never a fence — a fenced block is an
# example to scripts/example-regions.sh and is never found):
#
#   <!-- craft:visual -->
#   - page <name> :: <url>                     one or more; <name> [a-z0-9][a-z0-9-]*, unique;
#                                              <url> http://, https:// or file:// (a file inside the
#                                              project only, never one the secrets guard refuses to Read);
#                                              `agent-browser open <url>` is judged against
#                                              the user's deny / ask rules before anything runs
#   - modes :: <mode>[, <mode>]                optional, once; light and / or dark (default: light)
#   - login :: restore <key> check-text "<text>"
#   - login :: restore <key> check-url <glob>  optional, once, exactly one of the two forms (slice-115): the session
#                                              the human saved under <key> with scripts/visual-login.sh is restored,
#                                              never written — `--restore <key> --restore-save never` plus
#                                              `--restore-check-text <text>` (text only the logged-in first page
#                                              shows) or `--restore-check-url <glob>` (the URL the first page keeps
#                                              only when logged in). The marker is required: without it an expired
#                                              session that shows its login at the same URL would be measured
#                                              (slice-113 R1-5). <key> [A-Za-z0-9][A-Za-z0-9._-]{0,31}
#                                              (agent-browser's socket path limit); <text> in double
#                                              quotes, no `"` inside; no check-fn (arbitrary JavaScript — eval by
#                                              another name). agent-browser checks the marker when it restores, on
#                                              the first page's `open`; only `restoreStatus` `loaded` goes on
#                                              (a failed check is exit 0 there, the page opened anyway — probed on
#                                              0.41.0): `missing` → cannot-run session_missing:<key>,
#                                              `loaded_but_invalid` → session_expired:<key>, anything else or none →
#                                              session_not_restored:<key>:<status>, each with SAVE_CMD=
#   - login :: form <url> :: "<user field>" = "<user>" :: "<password field>" = "<password>" :: seed <file> [:: submit "<button>"] :: check-text "<text>"
#                                              or … :: check-url <glob> — one line, in place of `restore` (slice-121):
#                                              the project's public, local seed account, typed into the form at <url>
#                                              at the start of every browser session, so nothing is saved and nothing
#                                              expires. The fields and the button are CSS selectors; every quoted part
#                                              is in double quotes with no `"` inside (`input[name='email']`); <file>
#                                              is the tracked seed file that holds user and password word for word.
#                                              Every http(s) page is on the login's host (localhost is not 127.0.0.1);
#                                              the marker text shows after the login and on the first page.
#                                              scripts/visual-form-login.sh checks that origin and logs in — its
#                                              header lists each reason; one that is not `ok` → cannot-run
#                                              login_refused:<reason> or login_failed:<reason>; a browser that
#                                              restarted during the run → cannot-run login_lost:<page>
#   - server :: <command> :: <ready-url>       optional, once; judged against the user's deny / ask rules first
#                                              (scripts/permission-rule-match.sh), run by `bash -c` from the
#                                              project root in its own process group, ready when <ready-url>
#                                              answers (status below 500), stopped when the run ends. It must stay
#                                              in the foreground: a command that detaches (`… up -d`) reads
#                                              exited_0 and is not stopped. Something already answering
#                                              <ready-url> before the start is cannot-run (server_port_in_use)
#   - conflict :: <text>                       never written by hand: `--collect` (below) writes it into an epic
#                                              plan's block when two slices disagree; the block then reads
#                                              cannot-run (REASON=conflict:<text>) until the human resolves it
#   - design :: <ref>                          optional, once; the design reference the ui-checker agent puts
#                                              beside the screenshots (D44 → Design reference). <ref> is an
#                                              http:// or https:// URL, or a path relative to the project root
#                                              to an existing file inside the project, never one the secrets
#                                              guard refuses to Read. Not measured, not opened: the helper only
#                                              checks it and prints it as DESIGN= for the checker
#
# The block is the run of `- ` lines directly below the marker; each must match one of the six forms. A
# page / modes / login / server / design line anywhere else in `## Test Strategy` makes the block malformed.
# One marker.
#
# The widths are fixed: 768, 1024, 1280, 1920 (F10), viewport height 900. Per page × mode × width it measures,
# in the page itself: (1) the page wider than the viewport (documentElement scrollWidth > clientWidth + 1),
# (2) every element whose content reaches past it while it does not scroll on purpose — overflow-x auto /
# scroll, text-overflow ellipsis and a box hidden by design (at most 1 px wide or high — an .sr-only label —,
# visibility hidden, clipped) are no finding; an element containing another offender is not listed (the
# innermost names the place; <body> itself is scanned, so `body { overflow-x: hidden }` hides nothing) — with
# its widest child. A page must answer below 400 (401 / 403 too when a login is named) and its document must not be
# an error page in the browser either. After `open` it waits for the network to be idle (a page that never gets
# quiet is still measured), and each measure is taken only once two measurements 0.3 s apart agree (content a
# script renders after load is seen; never holding still is cannot-run). The helper verifies its own setup after
# each switch (the URL is the page's, innerWidth equals the width, prefers-color-scheme matches the mode) instead
# of trusting a version number. A redirect target is written without its query or fragment.
#
# Output (key=value lines; exit 0 whenever RESULT= is printed, an internal error included):
#   RESULT=pass|fail|cannot-run|none
#     pass        every measurement without a finding
#     fail        at least one measurement with a finding (FAILED= names <page>@<width>/<mode>)
#     cannot-run  the check could not run: REASON= says why (malformed block, a refused server or browser command,
#                 a file:// page outside the project or one the secrets guard refuses,
#                 agent-browser missing / too old — check-toolchain.sh's verdict —, python3 missing, a server
#                 already on its port, never ready or gone during the run, a page unreachable, an error page or
#                 redirected away, a page that never held still, a setup not applied, a screenshot not
#                 written, an internal error). Doubt is cannot-run, never a pass. A caller reads a missing
#                 RESULT= (a killed run) as cannot-run too.
#     none        no block in `## Test Strategy` — the slice is not measured (judging "in doubt a UI" is the
#                 caller's)
#   MEASURED=<n>  FINDINGS=<n>  FAILED=<list|->  ROUND=<n|->  EVIDENCE_DIR=<path relative to the project|->
#   REASON=<why>  (cannot-run / none)
#   DESIGN=<ref|->  the block's design reference, `-` without one (with every RESULT= but the two printed before
#                 the parser starts: python3 or scripts/example-regions.sh missing)
#   SAVE_CMD=<command>  only with a session_* REASON=: the command the human runs (as `! <command>`) to save the
#                 session again — scripts/visual-login.sh save with the block's key, first page and marker
#
#   visual-measure.sh --login --project <root> <slice-plan>
#       parses the block only — nothing runs, nothing is written — and prints the login, THE one reading of the
#       grammar for scripts/visual-browser.sh: `LOGIN=none` (no block or no login line), `LOGIN=malformed` with
#       REASON=, or `LOGIN=restore`, `LOGIN_KEY=<key>`, `LOGIN_CHECK=text|url`, `LOGIN_VALUE=<text or glob>`,
#       `LOGIN_URL=<the first page's URL>`, `SAVE_CMD=<command>`; or `LOGIN=form` with LOGIN_URL=, LOGIN_CHECK=, LOGIN_VALUE=,
#       LOGIN_FORM_URL=, LOGIN_USER_FIELD=, LOGIN_USER=, LOGIN_PASSWORD_FIELD=, LOGIN_SEED= and LOGIN_SUBMIT= (empty:
#       Enter). `--with-password` (scripts/visual-form-login.sh) adds LOGIN_PASSWORD=. Exit 0.
#
#   visual-measure.sh --collect <epic-plan> --project <root> <slice-plan>
#       (slice-117, D44 → Evidence) a3 carries a landed slice's block into its epic plan, so the epic check before a5
#       knows every page the epic built — the slice plan is closed by then. The slice plan is only read; the epic plan's
#       `## Test Strategy` (created directly above `## UX Demo Script`, else `## Autopilot Log`, else at the end) gets
#       one block, rewritten in place: pages united in order (an equal page line once), modes united, the login, server
#       and design line taken when the epic block has none. A page name with another URL, or a login / server / design
#       line that differs from the epic block's, is a conflict: the epic block keeps its own line and gains
#       `- conflict :: <slice-id>: <what>` — never a guess. Every other byte of the epic plan stays as it was. Prints
#       (exit 0): COLLECT=added|unchanged|none|malformed|conflict, PAGES=<n> (the epic block's pages), REASON= (none /
#       malformed), CONFLICT=<text> (one per new conflict line). `none`: the slice plan has no block — nothing written.
#
#   visual-measure.sh --serve start|stop --project <root> <slice-plan>
#       (slice-116) the block's `server` line for the ui-checker, which walks the Try-this steps against a running
#       server after the measure ended — in an autopilot run no human starts one. `start` judges the command against
#       the user's deny / ask rules, refuses a ready URL that already answers, starts it as the measure does (own
#       process group, ready below 500, the timeout above) and leaves it running; `stop` stops that group (TERM, then
#       KILL) and waits until it is gone. Run the measure first: it starts and stops the block's server itself and
#       refuses a port in use. The state lives in .craft/visual/<slice-id>/server.json (the output in server.log), is
#       rewritten, never removed, and a group is stopped only while its leader is the process the start recorded
#       (its start time) — never a later process that reuses the number. The plan is never written. Prints (exit 0):
#         SERVER=started|stopped|none|cannot-run
#           none        no block (REASON=no_block), no `server` line (no_server_line) or, for stop, nothing started
#                       (not_started); stop ends a recorded server even when the block or its line is gone
#           cannot-run  REASON= malformed:…, refused:server — <why>, server_port_in_use, server_not_ready:…,
#                       server_already_started:<pgid>, server_not_stopped:<pgid>, server_state_unreadable,
#                       server_state_unverifiable:<pgid>, server_start_unverifiable, internal_error:… — doubt,
#                       never a started server left behind
#           stopped     REASON=already_gone when the recorded leader no longer runs
#         URL=  PGID=  LOG=<path relative to the project>   with started / stopped and a recorded state
# Every run that gets past its own start (python3 and scripts/example-regions.sh present) appends one round
# `### Run <r> — <UTC datetime>` under `## Visual Evidence` (created directly after
# `## Verification Evidence`, else at the end of the plan); earlier rounds and the rest of the plan stay
# byte-identical. Screenshots: <project>/.craft/visual/<slice-id>/run-<r>/<page>-<width>-<mode>.png;
# .craft/visual/ carries its own `.gitignore` (`*`), so it is never dirt, whatever the project ignores.
# agent-browser runs with its working directory in .craft/visual/<slice-id>/ and with `--config` set to the empty
# config `scripts/visual-browser.sh --neutral-config` writes, so neither the human's ~/.agent-browser/config.json nor
# a ./agent-browser.json applies; the AGENT_BROWSER_* settings that would save or reuse a session, load another
# config or drive the human's own browser are not passed on — the names are `scripts/visual-browser.sh
# --dropped-env`'s, the one definition (no list, or no neutral config: cannot-run).
# No cookies / storage / state command is ever issued, and every call carries the deny-default action policy
# `scripts/visual-browser.sh --action-policy <root> measure` writes (no policy: cannot-run). A signal ends the run
# through its cleanup (server and browser stopped).
# Exit 2: usage error; 3: plan not found or not writable (no RESULT=).
#
# Test-only: CRAFT_TEST_VISUAL_READY_TIMEOUT (seconds to wait for the server, default 60).
# It never removes a file of the project (D34): the plan is rewritten through a temp file and an atomic rename.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

PROJECT=""
PLAN=""
LOGIN_ONLY=no
SERVE=""
COLLECT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) PROJECT="${2:-}"; shift 2 ;;
    --login) [[ "$LOGIN_ONLY" != no ]] || LOGIN_ONLY=yes; shift ;;
    --with-password) LOGIN_ONLY=password; shift ;;
    --collect) COLLECT="${2:-}"; [[ -n "$COLLECT" ]] || { echo "ERROR=missing_epic_plan" >&2; exit 2; }; shift 2 ;;
    --serve) SERVE="${2:-}"; [[ "$SERVE" == start || "$SERVE" == stop ]] || { echo "ERROR=serve_not_start_or_stop" >&2; exit 2; }; shift 2 ;;
    --*) echo "ERROR=unknown_argument:$1" >&2; exit 2 ;;
    *) [[ -z "$PLAN" ]] || { echo "ERROR=one_plan_only" >&2; exit 2; }; PLAN="$1"; shift ;;
  esac
done
[[ -n "$PROJECT" && -d "$PROJECT" ]] || { echo "ERROR=missing_project" >&2; exit 2; }
[[ -n "$PLAN" ]] || { echo "ERROR=missing_plan" >&2; exit 2; }
case "$PLAN" in /*) ;; *) PLAN="$PROJECT/$PLAN" ;; esac
if [[ -n "$COLLECT" ]]; then
  # --collect only reads the slice plan; the epic plan is the one written
  [[ -f "$PLAN" ]] || { echo "ERROR=plan_not_found:$PLAN" >&2; exit 3; }
  case "$COLLECT" in /*) ;; *) COLLECT="$PROJECT/$COLLECT" ;; esac
  [[ -f "$COLLECT" && -w "$COLLECT" ]] || { echo "ERROR=epic_plan_not_found:$COLLECT" >&2; exit 3; }
else
  [[ -f "$PLAN" && -w "$PLAN" ]] || { echo "ERROR=plan_not_found:$PLAN" >&2; exit 3; }
fi

cannot_run_early() {
  [[ -z "$COLLECT" ]] || { echo "COLLECT=malformed"; echo "REASON=$1"; exit 0; }
  [[ -z "$SERVE" ]] || { echo "SERVER=cannot-run"; echo "REASON=$1"; exit 0; }
  echo "RESULT=cannot-run"; echo "MEASURED=0"; echo "FINDINGS=0"; echo "FAILED=-"; echo "ROUND=-"
  echo "EVIDENCE_DIR=-"; echo "REASON=$1"
  exit 0
}

# No parser, no measurement: doubt is cannot-run, never a pass.
command -v python3 >/dev/null 2>&1 || cannot_run_early python3_not_found

# The plan with every example region blanked, line count kept (the one definition of "example").
BLANKED="$(mktemp)"
EPIC_BLANKED="$(mktemp)"
trap 'rm -f "$BLANKED" "$EPIC_BLANKED"' EXIT
bash "$SCRIPT_DIR/example-regions.sh" blank markdown "$PLAN" > "$BLANKED" 2>/dev/null \
  || cannot_run_early malformed:example_regions_unavailable
if [[ -n "$COLLECT" ]]; then
  bash "$SCRIPT_DIR/example-regions.sh" blank markdown "$COLLECT" > "$EPIC_BLANKED" 2>/dev/null \
    || cannot_run_early malformed:example_regions_unavailable
fi

PROJECT="$(cd "$PROJECT" && pwd -P)"
python3 - "$PLAN" "$BLANKED" "$PROJECT" "$SCRIPT_DIR" "$LOGIN_ONLY" "$SERVE" "$COLLECT" "$EPIC_BLANKED" <<'PY'
import datetime, json, os, re, shlex, shutil, signal, ssl, subprocess, sys, tempfile, time, urllib.error, urllib.parse, urllib.request

plan, blanked, project, script_dir, login_only, SERVE, COLLECT, epic_blanked = sys.argv[1:9]
with_password = login_only == "password"
login_only = login_only != "no"

# An internal error is doubt: it reads cannot-run (with a round once the plan is parsed) and exits 0 like every run
# that prints RESULT= — never a missing RESULT= a caller could misread. Installed first, so a plan that cannot be
# read is covered too; the `finally` cleanup has already run when the hook is called.
def _on_error(etype, value, tb):
    sys.__excepthook__(etype, value, tb)
    g = globals()
    if g.get("COLLECT"):
        # --collect: the epic plan is written by one atomic rename at the end, so an error leaves it as it was
        print("COLLECT=malformed\nREASON=internal_error:%s" % etype.__name__)
        sys.stdout.flush()
        os._exit(0)
    if g.get("SERVE"):
        # --serve: the group it may have started is stopped first; the plan is never written in this mode
        if g.get("_serve_proc") is not None:
            kill_group(g["_serve_proc"].pid)
        print("SERVER=cannot-run\nREASON=internal_error:%s" % etype.__name__)
        sys.stdout.flush()
        os._exit(0)
    try:
        if "append_round" in g and "ROUND" in g:
            g["append_round"](["- result · cannot-run · internal_error:" + etype.__name__])
    except Exception:
        pass
    d = g.get("design")
    print("RESULT=cannot-run\nMEASURED=0\nFINDINGS=0\nFAILED=-\nROUND=%s\nEVIDENCE_DIR=-\nREASON=internal_error:%s\nDESIGN=%s"
          % (g.get("ROUND", "-"), etype.__name__, str(d).replace("\n", " ") if d else "-"))
    sys.stdout.flush()
    os._exit(0)
sys.excepthook = _on_error

# A signal (a tool timeout, Esc) ends the run through the `finally` below, so the server's process group and the
# browser session are stopped instead of orphaned — an orphaned server would answer the next run's ready URL.
def _on_signal(signum, frame):
    raise SystemExit(128 + signum)
for _sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
    signal.signal(_sig, _on_signal)
MATCHER = os.path.join(script_dir, "permission-rule-match.sh")
GUARD = os.path.join(os.path.dirname(script_dir), "hooks", "secrets-guard.sh")
TOOLCHAIN = os.path.join(script_dir, "check-toolchain.sh")
MARKER = "<!-- craft:visual -->"
WIDTHS = (768, 1024, 1280, 1920)
HEIGHT = 900
READY_TIMEOUT = float(os.environ.get("CRAFT_TEST_VISUAL_READY_TIMEOUT") or 60)
CALL_TIMEOUT = 90

PAGE_RE = re.compile(r"- page ([a-z0-9][a-z0-9-]*) :: (\S+)")
MODES_RE = re.compile(r"- modes :: (.+)")
LOGIN_RE = re.compile(r'- login :: restore ([A-Za-z0-9][A-Za-z0-9._-]{0,31}) (?:check-text "([^"\x00-\x1f]+)"|check-url (\S+))')
Q = r'"([^"\x00-\x1f]+)"'
LOGIN_FORM_RE = re.compile(r"- login :: form (https?://\S+) :: %s = %s :: %s = %s :: seed (\S+)(?: :: submit %s)? :: (?:check-text %s|check-url (\S+))"
                           % (Q, Q, Q, Q, Q, Q))
LOGIN_ANY_RE = re.compile(r"- login :: .*")
SERVER_RE = re.compile(r"- server :: (.+?) :: (\S+)")
DESIGN_RE = re.compile(r"- design :: (\S+)")
CONFLICT_RE = re.compile(r"- conflict :: (.+)")
SHAPED_RE = re.compile(r"\s*[-*+]\s+(page|modes|login|server|design|conflict)\b.* :: ")

with open(plan, encoding="utf-8", newline="") as fh:
    original = fh.read()
lines = open(blanked, encoding="utf-8", newline="").read().split("\n")

def emit(result, measured=0, findings=0, failed=(), rnd="-", evdir="-", reason=None):
    print("RESULT=" + result)
    print("MEASURED=%d" % measured)
    print("FINDINGS=%d" % findings)
    print("FAILED=" + (",".join(failed) if failed else "-"))
    print("ROUND=%s" % rnd)
    print("EVIDENCE_DIR=" + evdir)
    if reason:
        print("REASON=" + reason)
    print("DESIGN=" + (neutral(design) if design else "-"))
    if SAVE_CMD and reason and reason.startswith("session_"):
        print("SAVE_CMD=" + SAVE_CMD)

SAVE_CMD = None

def neutral(s):
    # Text copied into the plan must never open an example region (verify-run.sh's rule, slice-051 R1-1).
    # ... and no line break, which could start a list item, a `## ` or a `### Run` line inside the round.
    return (str(s).replace("`", "'").replace("~~~", "~ ~ ~")
            .replace("<!--", "<! --").replace("-->", "-- >").replace("\r", " ").replace("\n", " "))

def code(s):
    return "`%s`" % neutral(s)

# --- the slice id (the evidence directory's name) -------------------------------------------------
m = re.search(r"(?m)^> (?:Slice|Epic)-ID:\s*(\S+)", original)
SLICE_ID = re.sub(r"[^a-z0-9-]", "-", (m.group(1) if m else os.path.splitext(os.path.basename(plan))[0]).lower())

# --- parse: the marker inside ## Test Strategy, then the run of `- ` lines ------------------------
def host_of(url):
    try:
        return (urllib.parse.urlsplit(url).hostname or "").lower()
    except ValueError:
        return ""

def parse_block(lines):
    # the one reading of the grammar: (pages, modes or None, login, server, design, conflicts, reasons, markers,
    # (first, end) line indexes of the block — the marker through its last `- ` line — or None)
    in_ts, markers, ts_lines = False, [], []
    for i, raw in enumerate(lines):
        line = raw.rstrip("\r")
        if line.startswith("## "):
            in_ts = line.strip() == "## Test Strategy"
            continue
        if in_ts:
            ts_lines.append(i)
            if line.strip() == MARKER:
                markers.append(i)

    pages, modes, login, server, design, conflicts, reasons = [], None, None, None, None, [], []
    if len(markers) > 1:
        reasons.append("malformed:%d_markers" % len(markers))
    elif markers:
        j = markers[0] + 1
        while j < len(lines) and lines[j].rstrip("\r").startswith("- "):
            text = lines[j].rstrip("\r")
            mp, mm, ml, ms = PAGE_RE.fullmatch(text), MODES_RE.fullmatch(text), LOGIN_RE.fullmatch(text), SERVER_RE.fullmatch(text)
            md, mf = DESIGN_RE.fullmatch(text), LOGIN_FORM_RE.fullmatch(text)
            if mp:
                name, url = mp.group(1), mp.group(2)
                if any(p[0] == name for p in pages):
                    reasons.append("malformed:duplicate_page_%s" % name)
                if not re.match(r"(https?|file)://", url):
                    reasons.append("malformed:url_scheme_line_%d" % (j + 1))
                pages.append((name, url))
            elif mm:
                vals = [v.strip() for v in mm.group(1).split(",") if v.strip()]
                if modes is not None or not vals or any(v not in ("light", "dark") for v in vals):
                    reasons.append("malformed:modes_line_%d" % (j + 1))
                modes = list(dict.fromkeys(vals))
            elif ml:
                if login is not None:
                    reasons.append("malformed:second_login_line_%d" % (j + 1))
                login = {"key": ml.group(1), "check": "text" if ml.group(2) is not None else "url",
                         "value": ml.group(2) if ml.group(2) is not None else ml.group(3)}
            elif mf:
                if login is not None:
                    reasons.append("malformed:second_login_line_%d" % (j + 1))
                g = mf.groups()
                login = {"form": g[0], "user_field": g[1], "user": g[2], "password_field": g[3], "password": g[4],
                         "seed": g[5], "submit": g[6] or "", "check": "text" if g[7] is not None else "url",
                         "value": g[7] if g[7] is not None else g[8]}
            elif text.startswith("- login :: form "):
                reasons.append("malformed:login_form_line_%d" % (j + 1))
            elif LOGIN_ANY_RE.fullmatch(text):
                # the old `restore <key>` without a logged-in marker, check-fn, or another shape (slice-115)
                reasons.append("malformed:login_line_%d_needs_check-text_or_check-url" % (j + 1))
            elif ms:
                if server is not None:
                    reasons.append("malformed:second_server_line_%d" % (j + 1))
                server = (ms.group(1).strip(), ms.group(2))
                if not re.match(r"https?://", server[1]):
                    reasons.append("malformed:ready_url_line_%d" % (j + 1))
            elif CONFLICT_RE.fullmatch(text):
                conflicts.append(CONFLICT_RE.fullmatch(text).group(1))
            elif md:
                if design is not None:
                    reasons.append("malformed:second_design_line_%d" % (j + 1))
                design = md.group(1)
                if re.match(r"[A-Za-z][A-Za-z0-9+.-]*:", design) and not re.match(r"https?://", design):
                    reasons.append("malformed:design_ref_line_%d" % (j + 1))
            else:
                reasons.append("malformed:line_%d" % (j + 1))
            j += 1
        if not pages and not any(r.startswith("malformed:line") for r in reasons):
            reasons.append("malformed:no_pages")
        if login and login.get("form"):
            # A cookie belongs to its host: a page on another one is logged out, whatever the login said (review R1-1).
            for name, url in pages:
                if not url.startswith("file://") and host_of(url) != host_of(login["form"]):
                    reasons.append("malformed:login_host_differs_from_page_%s" % name)
        block = set(range(markers[0], j))
        for k in ts_lines:
            if k not in block and SHAPED_RE.match(lines[k]):
                reasons.append("malformed:visual_line_outside_block_line_%d" % (k + 1))
    span = (markers[0], j) if len(markers) == 1 else None
    return pages, modes, login, server, design, conflicts, reasons, markers, span

pages, modes, login, server, design, conflicts, reasons, markers, _span = parse_block(lines)
for c in conflicts:
    reasons.append("conflict:" + c)
modes = modes or ["light"]

# What the human runs to save the session again: THE one definition, printed as SAVE_CMD= with every session_*
# reason here and by --login for scripts/visual-browser.sh.
FORM = bool(login and login.get("form"))
if login and not FORM and pages and not reasons:
    SAVE_CMD = " ".join(shlex.quote(a) for a in ["bash", os.path.join(script_dir, "visual-login.sh"), "save", "--project",
                                                  project, login["key"], pages[0][1], "--check-" + login["check"],
                                                  login["value"]])

# --- shared by the measure and --serve -----------------------------------------------------------
def refused_by_rule(command):
    # None when no deny / ask rule applies; otherwise why (a rule, or doubt — doubt refuses)
    try:
        out = subprocess.run(["bash", MATCHER, "--project", project, "--command", command],
                             capture_output=True, text=True, timeout=60).stdout
    except Exception:
        out = ""
    f = {}
    for line in out.splitlines():
        k, _, v = line.partition("=")
        f.setdefault(k, v)
    if f.get("MATCH") == "no":
        return None
    return ("rule %s (%s) in %s" % (f.get("RULE"), f.get("RULE_KIND"), f.get("RULE_SOURCE"))
            if f.get("MATCH") == "yes" else "doubt: " + (f.get("REASON") or "matcher_failed"))

def answers(url, timeout=3, below=500, also=()):
    # True when the URL answers with a status below `below` (or one of `also`). A server is ready at any status
    # below 500; a page must answer below 400 — an error page measured is no pass.
    try:
        # unverified on purpose: the probe sends no credentials and only asks for a status; a local dev CA (mkcert,
        # valet secure) that the browser trusts is missing from Python's store, and the browser judges the certificate
        with urllib.request.urlopen(url, timeout=timeout, context=ssl._create_unverified_context()) as r:
            return r.status < below or r.status in also, "HTTP %d" % r.status
    except urllib.error.HTTPError as e:
        return e.code < below or e.code in also, "HTTP %d" % e.code
    except Exception as e:
        return False, type(e).__name__

def evidence_dir():
    # <project>/.craft/visual/<slice-id>/, under a .craft/visual/ that ignores itself (never dirt, never committed)
    vroot = os.path.join(project, ".craft", "visual")
    base = os.path.join(vroot, SLICE_ID)
    os.makedirs(base, exist_ok=True)
    gi = os.path.join(vroot, ".gitignore")
    if not os.path.exists(gi):
        with open(gi, "w") as fh:
            fh.write("# CRAFT visual evidence (scripts/visual-measure.sh) — never committed\n*\n")
    return base

def kill_group(pgid):
    try:
        os.killpg(pgid, signal.SIGKILL)
    except OSError:
        pass

def launch(command, url, logpath):
    # The block's server: `bash -c` from the project root in its own process group, its output in `logpath`; ready
    # when `url` answers below 500. Returns (process, ready, seconds). A signal or an error during the wait stops the
    # group before it is raised on.
    with open(logpath, "wb") as log:
        proc = subprocess.Popen(["bash", "-c", command], cwd=project, stdin=subprocess.DEVNULL,
                                stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
    t0, ready = time.time(), False
    try:
        while time.time() - t0 < READY_TIMEOUT:
            if proc.poll() is not None:
                break
            if answers(url, timeout=2)[0]:
                ready = True
                break
            time.sleep(0.5)
    except BaseException:
        kill_group(proc.pid)
        raise
    return proc, ready, time.time() - t0

# --- --login: the parse only, for scripts/visual-browser.sh (nothing runs, nothing is written) ----
if login_only:
    if reasons:
        print("LOGIN=malformed\nREASON=" + (reasons[0] if len(reasons) == 1 else ",".join(reasons)))
    elif not markers or login is None:
        print("LOGIN=none")
    elif FORM:
        for k in ("check", "value", "form", "user_field", "user", "password_field", "seed", "submit") + (("password",) if with_password else ()):
            if k == "check":
                print("LOGIN=form")
            print("LOGIN_%s=%s" % ("FORM_URL" if k == "form" else k.upper(), login[k]))
        print("LOGIN_URL=" + pages[0][1])
    else:
        print("LOGIN=restore\nLOGIN_KEY=%s\nLOGIN_CHECK=%s\nLOGIN_VALUE=%s\nLOGIN_URL=%s\nSAVE_CMD=%s"
              % (login["key"], login["check"], login["value"], pages[0][1], SAVE_CMD))
    sys.exit(0)

# --- --collect: a landed slice's block into its epic plan (slice-117) — the slice plan is only read ----
if COLLECT:
    def done(state, n=0, reason=None, new_conflicts=()):
        print("COLLECT=" + state)
        print("PAGES=%d" % n)
        if reason:
            print("REASON=" + reason)
        for c in new_conflicts:
            print("CONFLICT=" + c)
        sys.exit(0)
    if not markers:
        done("none", reason="no_block")
    real = [r for r in reasons if not r.startswith("conflict:")]
    if real:
        done("malformed", reason="slice:" + ",".join(real))
    with open(COLLECT, encoding="utf-8", newline="") as fh:
        etext = fh.read()
    enl = "\r\n" if "\r\n" in etext else "\n"
    elines = open(epic_blanked, encoding="utf-8", newline="").read().split("\n")
    olines = etext.split("\n")
    e_pages, e_modes, e_login, e_server, e_design, e_conflicts, e_reasons, e_markers, e_span = parse_block(elines)
    e_real = [r for r in e_reasons if not r.startswith("conflict:")]
    if e_markers and e_real:
        done("malformed", n=len(e_pages), reason="epic:" + ",".join(e_real))
    sid = SLICE_ID
    # an epic block without a `- modes` line means light, as any block does (review R1-2): never drop it
    pages_out = list(e_pages)
    modes_out = list(e_modes) if e_modes is not None else (["light"] if e_markers else [])
    login_out, server_out, design_out, conflicts_out = e_login, e_server, e_design, list(e_conflicts)
    new = []
    for name, url in pages:
        have = [u for n2, u in pages_out if n2 == name]
        if not have:
            pages_out.append((name, url))
        elif have[0] != url:
            new.append("%s: page %s is %s here, %s in the epic" % (sid, name, url, have[0]))
    for mo in (modes or []):
        if mo not in modes_out:
            modes_out.append(mo)
    if login is not None:
        if login_out is None:
            login_out = login
        elif login_out != login:
            new.append("%s: another login line (%s)" % (sid, "form " + login["form"] if FORM else "restore " + login["key"]))
    if server is not None:
        if server_out is None:
            server_out = server
        elif server_out != server:
            new.append("%s: another server line (%s)" % (sid, server[1]))
    if design is not None:
        if design_out is None:
            design_out = design
        elif design_out != design:
            new.append("%s: another design reference (%s)" % (sid, design))
    new = [neutral(c) for c in new if neutral(c) not in conflicts_out]
    conflicts_out += new
    def fmt_login(l):
        if l.get("form"):
            return ('- login :: form %s :: "%s" = "%s" :: "%s" = "%s" :: seed %s' % (l["form"], l["user_field"], l["user"],
                                                                                      l["password_field"], l["password"], l["seed"])
                    + (' :: submit "%s"' % l["submit"] if l["submit"] else "")
                    + (' :: check-text "%s"' if l["check"] == "text" else " :: check-url %s") % l["value"])
        return ('- login :: restore %s check-text "%s"' % (l["key"], l["value"]) if l["check"] == "text"
                else "- login :: restore %s check-url %s" % (l["key"], l["value"]))
    block = [MARKER] + ["- page %s :: %s" % pu for pu in pages_out]
    if modes_out and modes_out != ["light"]:
        block.append("- modes :: " + ", ".join(modes_out))
    if login_out is not None:
        block.append(fmt_login(login_out))
    if server_out is not None:
        block.append("- server :: %s :: %s" % server_out)
    if design_out is not None:
        block.append("- design :: " + design_out)
    block += ["- conflict :: " + c for c in conflicts_out]
    if e_span is not None:
        a, b = e_span
        if [l.rstrip("\r") for l in olines[a:b]] == block:
            done("unchanged", n=len(pages_out))
        out = olines[:a] + [l + ("\r" if enl == "\r\n" else "") for l in block] + olines[b:]
        text = "\n".join(out)
    else:
        blk = enl.join(block)
        ts = next((k for k, l in enumerate(elines) if l.rstrip("\r").strip() == "## Test Strategy"), None)
        if ts is not None:
            # the section exists without a block: the block becomes its last lines
            nxt = next((k for k in range(ts + 1, len(elines)) if elines[k].startswith("## ")), len(elines))
            at = sum(len(l) + 1 for l in olines[:nxt]) if nxt < len(olines) else len(etext)
            before = etext[:at].rstrip("\r\n")
            text = before + enl + enl + blk + enl + (enl + etext[at:] if nxt < len(olines) else "")
        else:
            sec = "## Test Strategy" + enl + enl + blk + enl
            anchor = next((k for name in ("## UX Demo Script", "## Autopilot Log")
                           for k, l in enumerate(elines) if l.rstrip("\r").strip() == name), None)
            if anchor is not None:
                at = sum(len(l) + 1 for l in olines[:anchor])
                text = etext[:at] + sec + enl + etext[at:]
            else:
                text = etext.rstrip("\r\n") + enl + enl + sec
    d = os.path.dirname(COLLECT) or "."
    fd, tmp = tempfile.mkstemp(dir=d, prefix=".visual-collect-", suffix=".tmp")
    with os.fdopen(fd, "w", encoding="utf-8", newline="") as fh:
        fh.write(text)
    os.chmod(tmp, os.stat(COLLECT).st_mode & 0o7777)
    os.replace(tmp, COLLECT)
    done("conflict" if new else "added", n=len(pages_out), new_conflicts=new)

# --- --serve start|stop: the block's server for the ui-checker (slice-116) — the plan is never written ----
if SERVE:
    def say(state, reason=None, rec=None):
        print("SERVER=" + state)
        if reason:
            print("REASON=" + reason)
        if rec:
            print("URL=%s\nPGID=%s\nLOG=%s" % (rec.get("url", "-"), rec.get("pgid", "-"), rec.get("log", "-")))
        sys.stdout.flush()
        sys.exit(0)

    def started_at(pid):
        # the process's start time as `ps` prints it, "" when it is gone: a recorded group is only ever stopped while
        # its leader is the process the start recorded — never a later process that reuses the number
        try:
            return subprocess.run(["ps", "-o", "lstart=", "-p", str(pid)], capture_output=True, text=True,
                                  timeout=10).stdout.strip()
        except Exception:
            return ""

    def group_alive(pgid):
        try:
            os.killpg(pgid, 0)
            return True
        except ProcessLookupError:
            return False
        except OSError:
            return True   # it exists, but is not ours to signal: doubt, never "gone"

    def block_verdict():
        if reasons:
            say("cannot-run", reasons[0] if len(reasons) == 1 else ",".join(reasons))
        if not markers:
            say("none", "no_block")
        if not server:
            say("none", "no_server_line")

    # stop goes by the record, not by the block: a server started before the plan's `server` line was edited away still
    # runs. Without a record nothing is created, and the block answers as for start.
    if SERVE == "start" or not os.path.exists(os.path.join(project, ".craft", "visual", SLICE_ID, "server.json")):
        block_verdict()
    state_file = os.path.join(evidence_dir(), "server.json")
    try:
        with open(state_file, encoding="utf-8") as fh:
            rec = json.load(fh)
        if not isinstance(rec, dict):
            rec = {}
    except FileNotFoundError:
        rec = {}
    except Exception:
        say("cannot-run", "server_state_unreadable")
    running = rec.get("state") == "running" and isinstance(rec.get("pgid"), int) and rec["pgid"] > 1
    now_lstart = started_at(rec["pgid"]) if running else ""
    ours = running and bool(rec.get("lstart")) and now_lstart == rec["lstart"]
    if running and not now_lstart and group_alive(rec["pgid"]):
        # the group is there, but `ps` cannot say whether its leader is ours: doubt, never "gone"
        say("cannot-run", "server_state_unverifiable:%d" % rec["pgid"], rec)

    def record(r):
        # the state file is rewritten through a temp file and a rename, never removed (D34)
        fd, tmp = tempfile.mkstemp(dir=os.path.dirname(state_file), prefix=".server-", suffix=".tmp")
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(r, fh)
        os.replace(tmp, state_file)

    if SERVE == "stop":
        if not running:
            block_verdict()
            say("none", "not_started")
        if not ours:
            # the recorded leader is gone (it exited, or its number belongs to another process now): nothing of
            # ours is left to stop, and nothing else is touched
            rec["state"] = "stopped"
            record(rec)
            say("stopped", "already_gone", rec)
        pgid = rec["pgid"]
        for sig, wait in ((signal.SIGTERM, 5), (signal.SIGKILL, 5)):
            try:
                os.killpg(pgid, sig)
            except OSError:
                pass
            t0 = time.time()
            while time.time() - t0 < wait and group_alive(pgid):
                time.sleep(0.2)
            if not group_alive(pgid):
                break
        if group_alive(pgid):
            say("cannot-run", "server_not_stopped:%d" % pgid, rec)
        rec["state"] = "stopped"
        record(rec)
        say("stopped", None, rec)

    # start
    if ours and group_alive(rec["pgid"]):
        say("cannot-run", "server_already_started:%d" % rec["pgid"], rec)
    why = refused_by_rule(server[0])
    if why:
        say("cannot-run", "refused:server — " + neutral(why))
    # something already answering the ready URL would be checked in place of the block's server — doubt
    if answers(server[1], timeout=2)[0]:
        say("cannot-run", "server_port_in_use")
    logpath = os.path.join(evidence_dir(), "server.log")
    _serve_proc, ready, took = launch(server[0], server[1], logpath)
    if not ready:
        rc = _serve_proc.poll()
        kill_group(_serve_proc.pid)
        say("cannot-run", "server_not_ready" + (":exited_%d" % rc if rc is not None else ":timeout_%ds" % READY_TIMEOUT))
    lstart = started_at(_serve_proc.pid)
    if not lstart:
        # a server whose leader cannot be recognised again could never be stopped safely: not left running
        kill_group(_serve_proc.pid)
        say("cannot-run", "server_start_unverifiable")
    rec = {"state": "running", "pgid": _serve_proc.pid, "lstart": lstart, "command": server[0],
           "url": server[1], "log": os.path.relpath(logpath, project),
           "started": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")}
    try:
        record(rec)
    except BaseException:
        kill_group(_serve_proc.pid)   # a server nobody could stop again is never left running
        raise
    say("started", None, rec)

# --- evidence writer: append one round, everything else byte-identical ------------------------
def next_round():
    m = re.search(r"(?m)^## Visual Evidence[ \t]*\r?$", original)
    if not m:
        return 1
    nxt = re.search(r"(?m)^## ", original[m.end():])
    end = m.end() + nxt.start() if nxt else len(original)
    return len(re.findall(r"(?m)^### Run \d+ — ", original[m.end():end])) + 1

ROUND = next_round()

def append_round(body_lines, header_extra=""):
    nl = "\r\n" if "\r\n" in original else "\n"
    text = original
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    heading = "### Run %d — %s%s" % (ROUND, stamp, header_extra)
    block = nl.join([heading, ""] + body_lines) + nl
    m = re.search(r"(?m)^## Visual Evidence[ \t]*\r?$", text)
    if m:
        nxt = re.search(r"(?m)^## ", text[m.end():])
        end = m.end() + nxt.start() if nxt else len(text)
        section = text[m.end():end].rstrip("\r\n") + nl + nl + block + (nl if nxt else "")
        text = text[:m.end()] + section + text[end:]
    else:
        new = "## Visual Evidence" + nl + nl + block
        ve = re.search(r"(?m)^## Verification Evidence[ \t]*\r?$", text)
        nxt = re.search(r"(?m)^## ", text[ve.end():]) if ve else None
        if ve and nxt:
            at = ve.end() + nxt.start()
            text = text[:at] + new + nl + text[at:]
        else:
            text = text.rstrip("\r\n") + nl + nl + new
    d = os.path.dirname(plan) or "."
    fd, tmp = tempfile.mkstemp(dir=d, prefix=".visual-", suffix=".tmp")
    with os.fdopen(fd, "w", encoding="utf-8", newline="") as fh:
        fh.write(text)
    os.chmod(tmp, os.stat(plan).st_mode & 0o7777)
    os.replace(tmp, plan)

def stop(reason, body=(), measured=0, findings=0, failed=(), evdir="-"):
    append_round(list(body) + ["- result · cannot-run · " + neutral(reason)])
    emit("cannot-run", measured, findings, failed, ROUND, evdir, reason)
    sys.exit(0)

if reasons:
    stop(reasons[0] if len(reasons) == 1 else ",".join(reasons))

if not markers:
    append_round(["- result · none · no `%s` block in `## Test Strategy` — nothing measured" % neutral(MARKER)])
    emit("none", rnd=ROUND, reason="no_block")
    sys.exit(0)

# --- the user's rules first: every command the plan makes this helper run, before anything runs --
if server:
    why = refused_by_rule(server[0])
    if why:
        stop("refused:server", ["- server · %s · refused — %s · nothing ran" % (code(server[0]), neutral(why))])
def guard_verdict(fpath):
    # The secrets guard judges a file as the Read it amounts to: allow, or deny / ask / error (doubt refuses).
    event = {"hook_event_name": "PreToolUse", "tool_name": "Read", "session_id": "craft-visual-measure",
             "tool_input": {"file_path": fpath}, "cwd": project}
    try:
        g = subprocess.run(["bash", GUARD], input=json.dumps(event).encode(), capture_output=True, timeout=20,
                           env=dict(os.environ, CLAUDE_PROJECT_DIR=project))
        o = g.stdout.decode("utf-8", "replace").strip()
        if g.returncode == 0 and not o:
            return "allow"
        if o:
            return json.loads(o).get("hookSpecificOutput", {}).get("permissionDecision", "error")
    except Exception:
        pass
    return "error"

# The design reference as a path: the ui-checker Reads it, so it is held to the same line as a file:// page —
# inside the project, an existing file, never a secret one. A URL is the checker's to open, under the user's rules.
if design and not re.match(r"https?://", design):
    dpath = os.path.realpath(os.path.join(project, design))
    if os.path.commonpath([dpath, project]) != project:
        stop("refused:design_outside_project",
             ["- design · %s · refused — a path outside the project · nothing ran" % code(design)])
    if not os.path.isfile(dpath):
        stop("malformed:design_not_found",
             ["- design · %s · no such file in the project · nothing ran" % code(design)])
    verdict = guard_verdict(dpath)
    if verdict != "allow":
        stop("refused:design_secret_file",
             ["- design · a path the secrets guard does not allow (%s) · nothing ran" % verdict])

for name, url in pages:
    # A file:// page is read from inside the project only: the screenshot of any other file (a secret one
    # included) would land in .craft/visual/, which the secrets guard does not cover.
    if url.startswith("file://"):
        fpath = os.path.realpath(urllib.request.url2pathname(urllib.parse.urlsplit(url).path))
        if os.path.commonpath([fpath, project]) != project:
            stop("refused:file_outside_project:%s" % name,
                 ["- %s · %s · refused — a file:// page outside the project · nothing ran" % (name, code(url))])
        # ... and never a secret file: the secrets guard judges it as the Read it amounts to (deny, ask, doubt refuse)
        verdict = guard_verdict(fpath)
        if verdict != "allow":
            stop("refused:secret_file:%s" % name,
                 ["- %s · a file:// page the secrets guard does not allow (%s) · nothing ran" % (name, verdict)])
    # the browser call the plan's URL makes is judged as the user would see it run
    why = refused_by_rule("agent-browser open " + shlex.quote(url))
    if why:
        stop("refused:browser:%s" % name, ["- %s · %s · refused — %s · nothing ran" % (name, code(url), neutral(why))])

# --- the tool: agent-browser present and recent enough (check-toolchain.sh holds the minimum) ----
# Settings from the human's environment that would save a session, reuse one, or drive their own browser are not
# passed on: the run uses its own session and saves none (AGENT_BROWSER_ENCRYPTION_KEY stays, --restore needs it).
# The list is scripts/visual-browser.sh's (--dropped-env), the one definition for every CRAFT browser call;
# without it the run cannot keep the human's session out, so it does not run.
try:
    DROPPED = subprocess.run(["bash", os.path.join(script_dir, "visual-browser.sh"), "--dropped-env"],
                             capture_output=True, text=True, timeout=20).stdout.split()
except Exception:
    DROPPED = []
if not DROPPED:
    stop("dropped_env_unavailable", ["- scripts/visual-browser.sh --dropped-env gave no list · nothing ran"])
AB_ENV = {k: v for k, v in os.environ.items() if k not in DROPPED}

if not shutil.which("agent-browser"):
    stop("agent_browser_missing")
try:
    tc = subprocess.run(["bash", TOOLCHAIN], capture_output=True, text=True, timeout=60, env=AB_ENV).stdout
except Exception:
    tc = ""
ab = dict(l.partition("=")[::2] for l in tc.splitlines() if "=" in l).get("AGENT_BROWSER", "unknown")
if ab != "ok":
    stop("agent_browser_" + re.sub(r"[^a-z0-9]", "_", ab or "unknown"))

# --- the evidence directory, ignoring itself --------------------------------------------------
base = evidence_dir()
rundir = os.path.join(base, "run-%d" % ROUND)
os.makedirs(rundir, exist_ok=True)
EVDIR = os.path.relpath(rundir, project)
try:
    NEUTRAL_CONFIG = subprocess.run(["bash", os.path.join(script_dir, "visual-browser.sh"), "--neutral-config", project],
                                    capture_output=True, text=True, timeout=20).stdout.strip()
except Exception:
    NEUTRAL_CONFIG = ""
if not NEUTRAL_CONFIG or not os.path.isfile(NEUTRAL_CONFIG):
    stop("neutral_config_unavailable", ["- scripts/visual-browser.sh --neutral-config wrote no config · nothing ran"])
# Every call carries CRAFT's deny-default action policy for the measure: only the actions it issues (its own fixed
# MEASURE_JS through eval among them) — never cookies / storage / state. One definition, visual-browser.sh's.
try:
    POLICY = subprocess.run(["bash", os.path.join(script_dir, "visual-browser.sh"), "--action-policy", project, "measure-form" if FORM else "measure"],
                            capture_output=True, text=True, timeout=20).stdout.strip()
except Exception:
    POLICY = ""
if not POLICY or not os.path.isfile(POLICY):
    stop("action_policy_unavailable", ["- scripts/visual-browser.sh --action-policy wrote no policy · nothing ran"])

# --- the server -------------------------------------------------------------------------------
srv = None
def stop_server():
    if srv is not None:
        kill_group(srv.pid)
        try:
            srv.wait(timeout=10)
        except Exception:
            pass

def no_query(url):
    # a redirect target is written without its query and fragment: a login redirect can carry a code or a token
    u = urllib.parse.urlsplit(url or "")
    return urllib.parse.urlunsplit((u.scheme, u.netloc, u.path, "", ""))

body = []
if server:
    # Something already answering the ready URL (the human's dev server, an orphan) would be measured in place of
    # the block's server, which then fails to bind — doubt, never a measurement of the wrong server.
    if answers(server[1], timeout=2)[0]:
        stop("server_port_in_use", ["- server · %s · %s already answers before the start" % (code(server[0]), code(server[1]))],
             evdir=EVDIR)
    srv, ready, took = launch(server[0], server[1], os.path.join(rundir, "server.log"))
    if not ready:
        rc = srv.poll()
        stop_server()
        stop("server_not_ready" + (":exited_%d" % rc if rc is not None else ":timeout_%ds" % READY_TIMEOUT),
             ["- server · %s · not ready at %s" % (code(server[0]), code(server[1]))], evdir=EVDIR)
    body.append("- server · %s · ready at %s after %.1fs" % (code(server[0]), code(server[1]), took))

# --- the browser -----------------------------------------------------------------------------
SESSION = "craft-visual-%s-%d" % (SLICE_ID, os.getpid())
# The login is restored, never written (--restore-save never also stops the periodic autosave — probed on 0.41.0),
# and agent-browser checks the block's marker when it restores.
LOGIN_FLAGS = (["--restore", login["key"], "--restore-save", "never", "--restore-check-" + login["check"], login["value"]]
               if login and not FORM else [])
FLAGS = ["--config", NEUTRAL_CONFIG, "--action-policy", POLICY, "--session", SESSION] + LOGIN_FLAGS + ["--json"]

def session_stop(status, body_lines):
    # Only `loaded` is a restored, logged-in session; a failed marker check is exit 0 with the page opened anyway.
    st = str(status or "none")
    why = {"missing": "session_missing:%s" % login["key"],
           "loaded_but_invalid": "session_expired:%s" % login["key"]}.get(
        st, "session_not_restored:%s:%s" % (login["key"], re.sub(r"[^a-z0-9_]", "_", st.lower())))
    text = {"missing": "nothing is saved under the key",
            "loaded_but_invalid": "the saved session no longer shows the logged-in marker — expired or logged out"}.get(
        st, "restore status %s" % neutral(st))
    stop(why, body_lines + ["- login · %s · %s · save it again: %s" % (code(login["key"]), text, code(SAVE_CMD))],
         measured, findings, failed, EVDIR)

def ab_call(*args):
    try:
        p = subprocess.run(["agent-browser"] + FLAGS + [str(a) for a in args], cwd=base, stdin=subprocess.DEVNULL,
                           capture_output=True, text=True, timeout=CALL_TIMEOUT, env=AB_ENV)
    except Exception as e:
        return False, None, type(e).__name__
    for line in reversed(p.stdout.strip().splitlines()):
        try:
            j = json.loads(line)
        except ValueError:
            continue
        if isinstance(j, dict) and "success" in j:
            return bool(j.get("success")) and p.returncode == 0, (j.get("data") or {}), j.get("error")
    return False, None, (p.stderr.strip().splitlines() or ["no output"])[-1][:200]

MEASURE_JS = r"""(() => {
  const de = document.documentElement;
  const name = (e) => {
    let s = e.tagName.toLowerCase();
    if (e.id) return s + '#' + e.id;
    const c = Array.from(e.classList).slice(0, 2);
    return c.length ? s + '.' + c.join('.') : s;
  };
  const path = (e) => {
    if (e === document.body || e === de) return e.tagName.toLowerCase();
    const parts = [];
    for (let i = 0; i < 3 && e && e.nodeType === 1 && e !== document.body && e !== de; i++) {
      parts.unshift(name(e));
      if (e.id) break;
      e = e.parentElement;
    }
    return parts.join(' > ');
  };
  const hits = [];
  for (const el of (document.body ? [document.body, ...document.body.querySelectorAll('*')] : [])) {
    if (el.clientWidth === 0) continue;
    const over = el.scrollWidth - el.clientWidth;
    if (over <= 1) continue;
    const cs = getComputedStyle(el);
    if (cs.overflowX === 'auto' || cs.overflowX === 'scroll' || cs.textOverflow === 'ellipsis') continue;
    // hidden by design (an .sr-only label, a clipped or invisible box) is no visible overflow
    const box = el.getBoundingClientRect();
    if (box.width <= 1 || box.height <= 1 || cs.visibility === 'hidden') continue;
    if ((cs.clip && cs.clip !== 'auto') || /inset\((50|100)%/.test(cs.clipPath || '')) continue;
    hits.push([el, over]);
  }
  const inner = hits.filter(([el]) => !hits.some(([o]) => o !== el && el.contains(o)));
  const offenders = inner.slice(0, 20).map(([el, over]) => {
    let widest = null, w = -1;
    for (const c of el.children) { const r = c.getBoundingClientRect(); if (r.width > w) { w = r.width; widest = c; } }
    return { sel: path(el), over: over, widest: widest ? path(widest) : '' };
  });
  const nav = performance.getEntriesByType('navigation')[0];
  return { status: nav && nav.responseStatus ? nav.responseStatus : 0, href: location.href, innerWidth: innerWidth, dark: matchMedia('(prefers-color-scheme: dark)').matches,
           page: { sw: de.scrollWidth, cw: de.clientWidth }, offenders: offenders };
})()"""

def same_page(a, b):
    norm = lambda u: re.sub(r"#.*$", "", u or "").rstrip("/")
    return norm(a) == norm(b)

SETTLE_GAP, SETTLE_TRIES = 0.3, 10

def measure_settled(name, w, mode):
    # A page rendered by script after load (an SPA fetching its data) is measured only once two measurements
    # SETTLE_GAP apart agree; a page that never holds still within SETTLE_TRIES reads cannot-run.
    last = None
    for _ in range(SETTLE_TRIES):
        ok, data, err = ab_call("eval", MEASURE_JS)
        r = (data or {}).get("result") if ok else None
        if not isinstance(r, dict):
            stop("measure_failed:%s@%d/%s" % (name, w, mode), body + ["- %s · %d · %s · the measurement failed (%s)" % (name, w, mode, neutral(err))],
                 measured, findings, failed, EVDIR)
        sig = json.dumps(r, sort_keys=True)
        if sig == last:
            return r
        last = sig
        time.sleep(SETTLE_GAP)
    stop("not_settled:%s@%d/%s" % (name, w, mode), body + ["- %s · %d · %s · the page did not hold still within %d measurements" % (name, w, mode, SETTLE_TRIES)],
         measured, findings, failed, EVDIR)

def form_login():
    # A checker or demo session an earlier run left open is logged in to a server that may be gone: close it first, so
    # its next call logs in anew (visual-browser.sh takes a running session as logged in).
    for c in ("agent-browser session list", "agent-browser close"):
        why = refused_by_rule(c)
        if why:
            stop("login_refused:rule", body + ["- login · `%s` · refused — %s · nothing typed" % (c, neutral(why))], 0, 0, [], EVDIR)
    ok, data, _ = ab_call("session", "list")
    for s in (data or {}).get("sessions", []) if ok else []:
        if s in ("craft-ui-checker-" + SLICE_ID, "craft-demo-" + SLICE_ID):
            subprocess.run(["agent-browser", "--config", NEUTRAL_CONFIG, "--session", s, "close"], cwd=base,
                           stdin=subprocess.DEVNULL, capture_output=True, timeout=CALL_TIMEOUT, env=AB_ENV)
    # The seed account, typed into the page's form by the one helper all browser entries share (slice-121).
    try:
        out = subprocess.run(["bash", os.path.join(script_dir, "visual-form-login.sh"), "--project", project, os.path.abspath(plan), "--"] + FLAGS,
                             cwd=base, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=300, env=AB_ENV).stdout
    except Exception:
        out = ""
    r = dict(l.partition("=")[::2] for l in out.splitlines())
    if r.get("LOGIN") != "ok":
        state = r.get("LOGIN") if r.get("LOGIN") in ("refused", "failed") else "failed"
        why = r.get("REASON") or "no_answer"
        stop("login_%s:%s" % (state, neutral(why)),
             body + ["- login · %s · the form login %s (%s)" % (code(no_query(login["form"])), "failed" if state == "failed" else "was refused", neutral(why))],
             0, 0, [], EVDIR)

measured, findings, failed = 0, 0, []
try:
    if FORM:
        form_login()
    for name, url in pages:
        if not url.startswith("file://"):
            # an error page measured is no pass; behind a login, 401 / 403 without the session is expected
            up, why = answers(url, timeout=10, below=400, also=(401, 403) if login else ())
            if not up:
                stop("page_unreachable:%s" % name, body + ["- %s · %s · unreachable (%s)" % (name, code(url), neutral(why))],
                     measured, findings, failed, EVDIR)
        else:
            if not os.path.exists(urllib.request.url2pathname(url[len("file://"):])):
                stop("page_unreachable:%s" % name, body + ["- %s · %s · no such file" % (name, code(url))],
                     measured, findings, failed, EVDIR)
        ok, data, err = ab_call("open", url)
        if not ok:
            stop("page_unreachable:%s" % name, body + ["- %s · %s · the browser could not open it (%s)" % (name, code(url), neutral(err))],
                 measured, findings, failed, EVDIR)
        if FORM and ((data or {}).get("lifecycle") or {}).get("launched"):
            # a browser that restarted holds no login: its page would be measured logged out
            stop("login_lost:%s" % name, body + ["- %s · %s · the browser restarted and lost the login" % (name, code(url))],
                 measured, findings, failed, EVDIR)
        if login and not FORM:
            # The first open launches the browser, restores and checks the marker; a later open that reports a
            # lifecycle reports the same status. No status on the first open is doubt.
            lc = (data or {}).get("lifecycle")
            if name == pages[0][0] or lc is not None:
                status = (lc or {}).get("restoreStatus")
                if status != "loaded":
                    session_stop(status, body)
        # Network quiet first (data a page fetches after load); a page that never gets quiet (polling, a socket) is
        # still measured — measure_settled() decides whether it holds still.
        ok, _, err = ab_call("wait", "--load", "networkidle")
        if not ok:
            body.append("- %s · network not idle (%s) — measured once the layout held still" % (name, neutral(err)))
        for mode in modes:
            ok, _, err = ab_call("set", "media", mode)
            if not ok:
                stop("mode_not_applied:%s" % mode, body, measured, findings, failed, EVDIR)
            for w in WIDTHS:
                ok, _, err = ab_call("set", "viewport", w, HEIGHT)
                if not ok:
                    stop("viewport_not_applied:%d" % w, body, measured, findings, failed, EVDIR)
                r = measure_settled(name, w, mode)
                if not same_page(r.get("href"), url):
                    stop("redirected:%s" % name, body + ["- %s · %s · redirected to %s (a login, an expired session?)" % (name, code(url), code(no_query(r.get("href"))))],
                         measured, findings, failed, EVDIR)
                if (r.get("status") or 0) >= 400:
                    stop("page_status:%s:%d" % (name, r.get("status")), body + ["- %s · %s · the browser got HTTP %d" % (name, code(url), r.get("status"))],
                         measured, findings, failed, EVDIR)
                if r.get("innerWidth") != w:
                    stop("viewport_not_applied:%d" % w, body + ["- %s · %d · %s · the viewport reads %s px" % (name, w, mode, r.get("innerWidth"))],
                         measured, findings, failed, EVDIR)
                if bool(r.get("dark")) != (mode == "dark"):
                    stop("mode_not_applied:%s" % mode, body + ["- %s · %d · %s · prefers-color-scheme does not match" % (name, w, mode)],
                         measured, findings, failed, EVDIR)
                shot = os.path.join(rundir, "%s-%d-%s.png" % (name, w, mode))
                ok, _, err = ab_call("screenshot", shot)
                if not ok or not os.path.exists(shot):
                    stop("screenshot_failed:%s@%d/%s" % (name, w, mode), body, measured, findings, failed, EVDIR)
                found = []
                pg = r.get("page") or {}
                if (pg.get("sw") or 0) - (pg.get("cw") or 0) > 1:
                    found.append("page %d px > viewport %d px" % (pg.get("sw"), pg.get("cw")))
                for o in r.get("offenders") or []:
                    found.append("%s +%s px%s" % (o.get("sel"), o.get("over"),
                                                   " (widest: %s)" % o.get("widest") if o.get("widest") else ""))
                measured += 1
                rel = os.path.relpath(shot, project)
                if found:
                    findings += 1
                    failed.append("%s@%d/%s" % (name, w, mode))
                    body.append("- %s · %d · %s · fail · %s · %s" % (name, w, mode, neutral("; ".join(found)), code(rel)))
                else:
                    body.append("- %s · %d · %s · pass · %s" % (name, w, mode, code(rel)))
    # a server that died during the run may have left the pages to something else on its port
    if srv is not None and srv.poll() is not None:
        stop("server_exited_during_run:%d" % srv.returncode, body, measured, findings, failed, EVDIR)
finally:
    ab_call("close")
    stop_server()

result = "fail" if findings else "pass"
body.append("- result · %s · %s" % (result, "%d of %d measurements with findings" % (findings, measured)
                                      if findings else "%d measurements, no finding" % measured))
append_round(body, " · evidence: %s/" % EVDIR)
emit(result, measured, findings, failed, ROUND, EVDIR)
PY
