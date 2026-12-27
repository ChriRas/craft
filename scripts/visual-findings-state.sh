#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# visual-findings-state.sh — the record of the ui-checker's judgement (D44, epic-009 entry `ui-checker`).
#
# WHY ------------------------------------------------------------------------
# scripts/visual-measure.sh measures what a script can measure; the `ui-checker` agent judges the rest (readable,
# aligned, the Expected effect after each Try-this step, a design reference). Its judgement has to land in the plan
# the way a measurement does — written by a helper that reads the clock itself, numbers the findings and derives the
# verdict, never by the agent or the session that relays it. The verdict is DERIVED from the finding lines, never
# taken from a line that states it, and a measured overflow the checker passed over in silence is doubt: every
# `fail` measurement of the run the check judged must be answered by a finding at that place or a dismissal with
# its reason (an intended clipping, slice-113's R2-8). Doubt is never a pass.
#
# WHAT -----------------------------------------------------------------------
#   visual-findings-state.sh append --project <root> --plan <slice-plan> --run <r> --from <checker-file>
#   visual-findings-state.sh state  --project <root> --plan <slice-plan>
#   visual-findings-state.sh loop   --project <root> --plan <slice-plan>
#   visual-findings-state.sh land   --project <root> --plan <slice-plan> --phase5 command|human [--epic <epic-plan>]
#   visual-findings-state.sh accept --project <root> --plan <slice-plan|epic-plan>
#   visual-findings-state.sh gate   --project <root> --plan <epic-plan> --branch <epic-branch>
#
# The checker file (the agent writes it into .craft/visual/<slice-id>/run-<r>/checker.md; one item per line):
#
#   - finding · Heavy|Light · <page> · <where> · <deviation> · <screenshot|->
#   - dismissed · <page> · <width>/<mode> · <reason>
#   - note · <text>
#   - cannot-run · <reason>
#
#   <page>        [a-z0-9][a-z0-9-]* — a page of the block, or the page a Try-this step reached
#   <where>       <width>/<mode> (768/light …), `step <n>` (a Try-this step) or `-`
#   <screenshot>  a path relative to the project, an existing file under .craft/visual/, or `-`
#   Severity per the review rubric (D44 → Evidence): a visible layout defect is at least Light, an unusable page Heavy.
#   A cannot-run line makes the whole check cannot-run (the checker could not do its part: a login it may not
#   handle, a browser that failed, a page it could not reach). Blank lines are ignored; any other line is
#   malformed. A field must not contain ` · `.
#
# `append` writes one round at the end of the plan's `## Visual Evidence` (which visual-measure.sh created; the
# measure round `### Run <r>` must stand there) and prints the state of that round; every other byte of the plan
# stays as it was:
#
#   ### Check <c> — <UTC datetime> · run <r>
#
#   - V<c>-<n> · Heavy|Light · <page> · <where> · <deviation> · `<screenshot>`
#   - dismissed · <page> · <width>/<mode> · <reason>
#   - note · <text>
#   - cannot-run · <reason>
#   - malformed · <the line, neutralised>
#   - verdict · <pass|fail|cannot-run> · <summary>
#
# `state` reads the last `### Check` round of the plan and derives its verdict again from its lines (a hand edit to
# the verdict line changes nothing). Both print, one key per line (exit 0):
#
#   VERDICT=pass|fail|cannot-run|none
#     pass        no Heavy finding, no malformed line, every measured `fail` of the run answered (Light findings pass)
#     fail        a Heavy finding, a malformed line or an unanswered measured `fail` (REASON= names which)
#     cannot-run  the checker said why it could not check (REASON=), or the round has no line at all
#     none        `state` only: no checker round in the plan, or the last one judged an earlier run than the plan's
#                 last `### Run` (REASON=stale_check:<r><<R> — a later measure that no check followed: a measure
#                 that could not run, or a checker that wrote nothing; review R1-5). Its counts are then 0.
#   CHECK=<c|->  RUN=<r|->  LATEST_RUN=<R|->  HEAVY=<n>  LIGHT=<n>  DISMISSED=<n>  MALFORMED=<n>  UNANSWERED=<page@width/mode,…|->
#   REASON=<why>  (fail / cannot-run / none)
#   FINDING=<the round's finding line without its leading "- ">   one per finding, in order
#
# `loop` (slice-116, D44 → Loop cap) is the autopilot's breaker for check → finding → fix → check, derived from the
# plan and never stored, like review-findings-state.sh's ping-pong breaker. Every `### Check` round's verdict is
# derived again; the failing rounds since the last `pass` are the loop's rounds (a `cannot-run` round neither counts
# nor resets — no fix was judged in it). It prints:
#
#   LAST=pass|fail|cannot-run|none   the last round's verdict
#   ROUNDS=<n>    the failing rounds since the last pass (0 unless LAST=fail)
#   CAP=<n>       the cap, one constant (3); a per-project override is a follow-up
#   TRIP=cap|returning|-
#     cap         ROUNDS reached CAP
#     returning   a Heavy finding of the last round stands at the same <page>@<where> as a Heavy finding of the
#                 failing round before it — the fix did not hold; a Light finding never trips (Light passes)
#   RETURNING=<page@where,…|->   CHECKS=<c,…|->  (the counted rounds)
#
# After a trip the count stands: a run resumed after /craft:unblock checks once more — a pass lands, a fail stops again.
#
# `land` is /craft:execute a3's lock (D44 → Evidence: no slice with a UI lands without its passed check). It prints
# LAND=yes|no and REASON=:
#
#   yes  no_visual_block    the plan's `## Test Strategy` carries no `<!-- craft:visual -->` marker, and the slice's diff
#        touches no page the stack-pack knows (scripts/ui-paths-state.sh match, slice-120; no pack: only the plan counts)
#   yes  no_visible_change:<reason>   no marker, pages touched, and the human released it before the build
#   no   ui_paths_touched:<n>:<file,…>   no marker, pages touched, no valid release — unless Phase 5 was the human's
#        (phase5_by_human / accepted_by_human below apply here too); at most three files are named, then
#        `:release_line_not_logged` when the plan carries a release line that was not logged before the build
#   no   ui_paths_unknown:<why>   the match is in doubt (a malformed declaration, git unreadable, the helper failing)
#   yes  phase5_by_human    --phase5 human: the human passed Phase 5 ([W]) after seeing the Visual check — their call
#   yes  accepted_by_human:<UTC>   the human's `[W]` (`accept`, below) is the last round of `## Visual Evidence` and
#        no full verification round is newer — a slice the human passed after a stop lands although its last check
#        did not pass; a3 then records Phase 5 as the human's (review R1-1)
#   yes  pass:check_<c>     the last check passed, and no full verification round came after it
#   no   verdict:<v>[:<reason>]   the last check is not a pass (`state`'s verdict: fail, cannot-run, none, stale)
#   no   check_before_verification:<check UTC><<verify UTC>   a full `### Run` of `## Verification Evidence` is newer
#        than the passing check (a review loop-back walked Phase 4 and 5 again, and no check judged the new code)
#
# `--phase5` is a3 step 1's answer: `command` (verified by command) or `human` ([W]).
#
# `accept` (review R1-1) records the human's `[W]` in an interactive `/craft:test`, and — on an epic plan (`> Epic-ID:`)
# — the human's acceptance of the epic check's findings, run as `! <command>` from /craft:execute a4-epic-check's stop
# (slice-117). Nobody else runs it: the builder's Subagent Mode never does, an acceptance is the human's and nobody
# else's. For a plan with a visual block it appends
#
#   ### Accepted — <UTC datetime> · by you ([W]) · check <c|->
#
#   - note · Phase 5 passed by the human after the last check; /craft:execute a3 lands the slice on it
#
# (on an epic plan the note reads `- note · the epic check's findings accepted by the human; /craft:execute a5 asks
# on it`)
# at the end of `## Visual Evidence` (created like visual-measure.sh creates it) and prints ACCEPT=written, CHECK=,
# AT=; without a block it writes
# nothing (ACCEPT=none, REASON=no_visual_block) — unless the slice is held for touched pages (slice-120). A later `### Run` / `### Check` round
# or a newer full verification round supersedes it (`land`). `loop` reads it like a pass: the rounds before it are
# the human's, never counted again.
#
# `gate` (slice-117, D44 → Evidence) is the lock before /craft:execute a5: the merge question is reached only over
# fresh evidence of the epic check. It reads the epic plan (its block is the one `visual-measure.sh --collect` carried
# over from the landed slices) and git, writes nothing, and prints GATE=open|closed and REASON=:
#
#   open    no_visual_block                 the epic plan carries no block — no slice of the epic had pages
#   open    accepted_by_human:<UTC>         the human's `accept` is the section's last round and newer than the
#                                           branch's last commit
#   open    pass:check_<c>                  the last check passed and is newer than the branch's last commit
#   closed  verdict:<v>[:<reason>]          the last check is not a pass (fail, cannot-run, none, stale)
#   closed  check_older_than_branch:<check UTC><<commit UTC>   code changed after the passing check
#   closed  accepted_older_than_branch:<UTC><<commit UTC>      code changed after the human's acceptance
#   closed  branch_unreadable:<branch>      git could not name the branch's last commit — doubt
#   closed  slice_unchecked:<slice-id>      a `### <slice-id> —` block of `## UX Demo Script` without a `- Visual
#                                           check:` line of a3's forms (passed (check <c>) · accepted by you ([W]) ·
#                                           Phase 5 by you ([W]) · no visible change (released by you) · no pages)
#
# "The branch's last commit" is the newest commit on <epic-branch> touching anything but `.claude/plans/` (the
# plans' own bookkeeping changes no page), its committer date in UTC; a check or acceptance at the same second counts
# as newer. Also printed: CHECK=<c|->, COMMIT_AT=<UTC|->, one `SLICE=<slice-id> VISUAL=<phrase|->` per demo block.
#
# Errors (stderr, no VERDICT= / LAST= / LAND=): exit 2 usage (also `land` without --phase5 command|human); exit 3 plan not found / not writable, no `## Visual Evidence`, no
# `### Run <r>` in it, the checker file unreadable. Example regions are scripts/example-regions.sh's answer (a
# round in a fence is an example). It never removes a file (D34): the plan is rewritten through a temp file and an
# atomic rename.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() { echo "usage: visual-findings-state.sh append --project <root> --plan <plan> --run <r> --from <file> | state|loop|accept --project <root> --plan <plan> | land --project <root> --plan <plan> --phase5 command|human | gate --project <root> --plan <epic-plan> --branch <branch>" >&2; exit 2; }

MODE="${1:-}"; shift || true
case "$MODE" in append|state|loop|land|accept|gate) ;; *) usage ;; esac
PROJECT="" PLAN="" RUN="" FROM="" PHASE5="" BRANCH="" EPIC=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) PROJECT="${2:-}"; shift 2 ;;
    --plan) PLAN="${2:-}"; shift 2 ;;
    --run) RUN="${2:-}"; shift 2 ;;
    --from) FROM="${2:-}"; shift 2 ;;
    --phase5) PHASE5="${2:-}"; shift 2 ;;
    --branch) BRANCH="${2:-}"; shift 2 ;;
    --epic) EPIC="${2:-}"; shift 2 ;;
    *) echo "ERROR=unknown_argument:$1" >&2; exit 2 ;;
  esac
done
[[ -n "$PROJECT" && -d "$PROJECT" ]] || { echo "ERROR=missing_project" >&2; exit 2; }
[[ -n "$PLAN" ]] || { echo "ERROR=missing_plan" >&2; exit 2; }
if [[ "$MODE" == append ]]; then
  [[ "$RUN" =~ ^[1-9][0-9]*$ ]] || { echo "ERROR=run_not_a_number" >&2; exit 2; }
  [[ -n "$FROM" ]] || { echo "ERROR=missing_from" >&2; exit 2; }
  [[ -r "$FROM" && -f "$FROM" ]] || { echo "ERROR=checker_file_unreadable:$FROM" >&2; exit 3; }
fi
if [[ "$MODE" == gate ]]; then
  [[ -n "$BRANCH" ]] || { echo "ERROR=missing_branch" >&2; exit 2; }
fi
if [[ "$MODE" == land ]]; then
  [[ "$PHASE5" == command || "$PHASE5" == human ]] || { echo "ERROR=phase5_not_command_or_human" >&2; exit 2; }
fi
PROJECT="$(cd "$PROJECT" && pwd -P)"
case "$PLAN" in /*) ;; *) PLAN="$PROJECT/$PLAN" ;; esac
[[ -f "$PLAN" ]] || { echo "ERROR=plan_not_found:$PLAN" >&2; exit 3; }
[[ ( "$MODE" != append && "$MODE" != accept ) || -w "$PLAN" ]] || { echo "ERROR=plan_not_writable:$PLAN" >&2; exit 3; }
command -v python3 >/dev/null 2>&1 || { echo "ERROR=python3_not_found" >&2; exit 3; }

BLANKED="$(mktemp)"
trap 'rm -f "$BLANKED"' EXIT
bash "$SCRIPT_DIR/example-regions.sh" blank markdown "$PLAN" > "$BLANKED" 2>/dev/null \
  || { echo "ERROR=example_regions_unavailable" >&2; exit 3; }

python3 - "$MODE" "$PROJECT" "$PLAN" "$BLANKED" "$RUN" "$FROM" "$PHASE5" "$BRANCH" "$EPIC" "$SCRIPT_DIR" <<'PY'
import datetime, os, re, subprocess, sys, tempfile

mode, project, plan, blanked, run, src, phase5, branch, epic, scripts = sys.argv[1:11]
SEP = " · "
NAME = r"[a-z0-9][a-z0-9-]*"
PLACE = r"\d+/(?:light|dark)"
WHERE = r"(?:%s|step \d+|-)" % PLACE

with open(plan, encoding="utf-8", newline="") as fh:
    original = fh.read()
nl = "\r\n" if "\r\n" in original else "\n"
# Everything is read from the blanked copy (an example region reads empty); the original is only rewritten.
orig_lines = original.split("\n")
blank_lines = open(blanked, encoding="utf-8", newline="").read().split("\n")

def die(msg):
    sys.stderr.write("ERROR=%s\n" % msg)
    sys.exit(3)

def neutral(s):
    # Nothing the checker wrote may open an example region, a heading or a new line in the plan.
    return (str(s).replace("`", "'").replace("~~~", "~ ~ ~").replace("<!--", "<! --").replace("-->", "-- >")
            .replace("\r", " ").replace("\n", " "))

def section_bounds(name):
    # [start, end) line indexes of a `## <name>` section, judged on the blanked copy.
    start = None
    for i, raw in enumerate(blank_lines):
        line = raw.rstrip("\r")
        if line.startswith("## "):
            if start is not None:
                return start, i
            if line.strip() == "## " + name:
                start = i
    return (start, len(blank_lines)) if start is not None else (None, None)

def rounds(kind, lo, hi):
    # {number: [line indexes of its body]} for `### Run <r> — …` / `### Check <c> — …` inside [lo, hi)
    out, cur = {}, None
    rx = re.compile(r"### %s (\d+) — " % kind)
    for i in range(lo + 1, hi):
        line = blank_lines[i].rstrip("\r")
        if line.startswith("### "):
            m = rx.match(line)
            cur = int(m.group(1)) if m else None
            if cur is not None:
                out.setdefault(cur, [])
            continue
        if cur is not None:
            out[cur].append(i)
    return out

def measured_fails(run_no, lo, hi):
    # the places of run <r> that visual-measure recorded as `fail`
    body = rounds("Run", lo, hi).get(run_no, [])
    out = []
    for i in body:
        parts = blank_lines[i].rstrip("\r").split(SEP)
        if len(parts) >= 4 and parts[3] == "fail" and re.fullmatch(r"- " + NAME, parts[0]) \
                and parts[1].isdigit() and parts[2] in ("light", "dark"):
            out.append("%s@%s/%s" % (parts[0][2:], parts[1], parts[2]))
    return out

def shot_ok(path):
    if path == "-":
        return True
    real = os.path.realpath(os.path.join(project, path))
    root = os.path.realpath(os.path.join(project, ".craft", "visual"))
    return os.path.commonpath([real, root]) == root and os.path.isfile(real)

def judge(items, fails):
    # items: parsed (kind, fields) tuples; returns the state dict. The verdict is derived here, nowhere else.
    heavy = sum(1 for k, f in items if k == "finding" and f[0] == "Heavy")
    light = sum(1 for k, f in items if k == "finding" and f[0] == "Light")
    dismissed = [f for k, f in items if k == "dismissed"]
    malformed = sum(1 for k, f in items if k == "malformed")
    cannot = [f[0] for k, f in items if k == "cannot-run"]
    answered = set()
    for k, f in items:
        if k == "finding" and re.fullmatch(PLACE, f[2]):
            answered.add("%s@%s" % (f[1], f[2]))
        if k == "dismissed":
            answered.add("%s@%s" % (f[0], f[1]))
    unanswered = [p for p in fails if p not in answered]
    if cannot:
        verdict, reason = "cannot-run", cannot[0]
    elif not items:
        verdict, reason = "cannot-run", "empty_check"
    else:
        why = []
        if heavy:
            why.append("heavy:%d" % heavy)
        if malformed:
            why.append("malformed:%d" % malformed)
        if unanswered:
            why.append("unanswered:%d" % len(unanswered))
        verdict, reason = ("fail", ",".join(why)) if why else ("pass", None)
    return dict(verdict=verdict, reason=reason, heavy=heavy, light=light, dismissed=len(dismissed),
                malformed=malformed, unanswered=unanswered)

def emit(st, check, run_no, finding_lines, latest_run="-"):
    print("VERDICT=" + st["verdict"])
    print("CHECK=%s" % check)
    print("RUN=%s" % run_no)
    print("LATEST_RUN=%s" % latest_run)
    for k in ("heavy", "light", "dismissed", "malformed"):
        print("%s=%d" % (k.upper(), st[k]))
    print("UNANSWERED=" + (",".join(st["unanswered"]) or "-"))
    if st["reason"]:
        print("REASON=" + st["reason"])
    for line in finding_lines:
        print("FINDING=" + line)

ve_lo, ve_hi = section_bounds("Visual Evidence")
CAP = 3  # D44 → Loop cap: three check → finding → fix → check rounds; the per-project override is a follow-up

def none_state(reason):
    return dict(verdict="none", reason=reason, heavy=0, light=0, dismissed=0, malformed=0, unanswered=[])

def heads():
    # every `### ` heading of ## Visual Evidence in order: (line index, kind, number or None, UTC or None)
    out = []
    if ve_lo is None:
        return out
    for i in range(ve_lo + 1, ve_hi):
        line = blank_lines[i].rstrip("\r")
        if not line.startswith("### "):
            continue
        m = re.match(r"### (Run|Check) (\d+) — (\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ)?", line)
        a = re.match(r"### Accepted — (\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ) · by you \(\[W\]\) · check (?:\d+|-)\s*$", line)
        if m:
            out.append((i, m.group(1), int(m.group(2)), m.group(3)))
        elif a:
            out.append((i, "Accepted", None, a.group(1)))
        else:
            out.append((i, "other", None, None))
    return out

def last_full_verify():
    # the newest full `### Run` of ## Verification Evidence (a ` · only:` subset round never counts — a3 step 1)
    vl, vh = section_bounds("Verification Evidence")
    at = ""
    if vl is not None:
        for i in range(vl + 1, vh):
            m = re.match(r"### Run \d+ — (\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ)(?: · review rounds: \d+)?\s*$",
                         blank_lines[i].rstrip("\r"))
            if m:
                at = max(at, m.group(1))
    return at

def has_visual_block():
    in_ts, found = False, False
    for raw in blank_lines:
        line = raw.rstrip("\r")
        if line.startswith("## "):
            in_ts = line.strip() == "## Test Strategy"
        elif in_ts and line.strip() == "<!-- craft:visual -->":
            found = True
    return found

def ui_match():
    # the slice's diff against the stack-pack's pages (scripts/ui-paths-state.sh): (state, files, release, reason)
    cmd = ["bash", os.path.join(scripts, "ui-paths-state.sh"), "match", "--project", project, "--plan", plan]
    try:
        r = subprocess.run(cmd + (["--epic", epic] if epic else []), capture_output=True, text=True, timeout=120)
    except Exception as e:
        return "unknown", [], "", "match_failed:" + type(e).__name__
    kv = [l.split("=", 1) for l in r.stdout.splitlines() if "=" in l]
    one = lambda k: next((v for n, v in kv if n == k), "")
    if r.returncode != 0 or not one("STATE"):
        return "unknown", [], "", "match_failed:exit_%d" % r.returncode
    return one("STATE"), [v for n, v in kv if n == "FILE"], one("RELEASE"), one("REASON")

def check_head(c):
    # the `### Check <c> — <UTC> · run <r>` heading: (UTC datetime or None, run number or None)
    head = next(blank_lines[i] for i in range(ve_lo, ve_hi) if re.match(r"### Check %d — " % c, blank_lines[i]))
    m = re.search(r" · run (\d+)\s*$", head.rstrip("\r"))
    s = re.match(r"### Check \d+ — (\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ) · ", head)
    return (s.group(1) if s else None, int(m.group(1)) if m else None)

def derive(c, checks):
    # one checker round, its verdict derived again from its lines: (state, run, finding lines, Heavy places)
    run_no = check_head(c)[1]
    items, findings, heavy_at = [], [], []
    for i in checks[c]:
        line = blank_lines[i].rstrip("\r")
        if not line.strip():
            continue
        parts = line.split(SEP)
        if re.fullmatch(r"- V%d-\d+" % c, parts[0]) and len(parts) == 6 and parts[1] in ("Heavy", "Light") \
                and re.fullmatch(NAME, parts[2]) and re.fullmatch(WHERE, parts[3]) and parts[4].strip():
            items.append(("finding", parts[1:]))
            findings.append(line[2:])
            if parts[1] == "Heavy":
                heavy_at.append("%s@%s" % (parts[2], parts[3]))
        elif parts[0] == "- dismissed" and len(parts) == 4 and re.fullmatch(NAME, parts[1]) \
                and re.fullmatch(PLACE, parts[2]) and parts[3].strip():
            items.append(("dismissed", parts[1:]))
        elif parts[0] == "- note" and len(parts) >= 2:
            items.append(("note", parts[1:]))
        elif parts[0] == "- cannot-run" and len(parts) >= 2 and parts[1].strip():
            items.append(("cannot-run", [SEP.join(parts[1:])]))
        elif parts[0] in ("- verdict", "- unanswered"):
            continue  # display only: both are derived again here, never read
        else:
            items.append(("malformed", [line]))
    if run_no is None:
        items.append(("malformed", ["no run number in the round's heading"]))
    fails = measured_fails(run_no, ve_lo, ve_hi) if run_no else []
    return judge(items, fails), run_no, findings, heavy_at

def last_state():
    # the last checker round as `state` reports it: (state, check, run, finding lines, latest run)
    if ve_lo is None:
        return none_state("no_visual_evidence"), "-", "-", [], "-"
    checks = rounds("Check", ve_lo, ve_hi)
    runs = rounds("Run", ve_lo, ve_hi)
    latest = max(runs) if runs else "-"
    if not checks:
        return none_state("no_check_round"), "-", "-", [], latest
    c = max(checks)
    run_no = check_head(c)[1]
    if run_no and runs and run_no < latest:
        # a later measure that no check followed: the last check speaks for an earlier page state, never for now
        return none_state("stale_check:%d<%d" % (run_no, latest)), c, run_no, [], latest
    st, run_no, findings, _ = derive(c, checks)
    return st, c, run_no if run_no else "-", findings, latest

# --- state: the last checker round, its verdict derived again ---------------------------------------
if mode == "state":
    st, c, run_no, findings, latest = last_state()
    emit(st, c, run_no, findings, latest)
    sys.exit(0)

# --- loop: the autopilot's check → finding → fix → check rounds, derived (D44 → Loop cap) -------------
if mode == "loop":
    checks = rounds("Check", ve_lo, ve_hi) if ve_lo is not None else {}
    counted = []  # the failing rounds since the last pass, oldest first: (check, Heavy places)
    last = "none"
    for _, kind, c, _ in heads():
        if kind == "Accepted":
            counted = []  # the human's [W]: the rounds before it are theirs, never counted again
            continue
        if kind != "Check" or c not in checks:
            continue
        st, _, _, heavy_at = derive(c, checks)
        last = st["verdict"]
        if last == "pass":
            counted = []
        elif last == "fail":
            counted.append((c, heavy_at))
        # a cannot-run round neither counts nor resets: no fix was judged in it
    returning = []
    if len(counted) >= 2:
        before = set(counted[-2][1])
        returning = [p for p in counted[-1][1] if p in before]
    trip = "-"
    if counted and last == "fail":
        if len(counted) >= CAP:
            trip = "cap"
        elif returning:
            trip = "returning"
    rounds_now = len(counted) if last == "fail" else 0
    print("LAST=" + last)
    print("ROUNDS=%d" % rounds_now)
    print("CAP=%d" % CAP)
    print("TRIP=" + trip)
    print("RETURNING=" + (",".join(returning) if trip == "returning" else "-"))
    print("CHECKS=" + (",".join(str(c) for c, _ in counted) if rounds_now else "-"))
    sys.exit(0)

# --- land: may /craft:execute a3 land this slice? (D44 → Evidence: no slice with a UI without its pass) -----
if mode == "land":
    def say(land, reason):
        print("LAND=" + land)
        print("REASON=" + reason)
        sys.exit(0)
    held = ""
    if not has_visual_block():
        state, files, release, why = ui_match()
        if state == "released":
            say("yes", "no_visible_change:" + release)
        if state not in ("touched", "unknown"):
            say("yes", "no_visual_block")
        held = ("ui_paths_touched:%d:%s%s" % (len(files), ",".join(files[:3]), ",…" if len(files) > 3 else "")
                + (":" + why if why else "") if state == "touched" else "ui_paths_unknown:" + (why or "-"))
    if phase5 == "human":
        say("yes", "phase5_by_human")
    verify_at = last_full_verify()
    hs = heads()
    if hs and hs[-1][1] == "Accepted" and hs[-1][3] >= verify_at:
        # the human's [W] after the last round, and no verification since: their call (review R1-1)
        say("yes", "accepted_by_human:%s" % hs[-1][3])
    if held:
        say("no", held)
    st, c, _, _, _ = last_state()
    if st["verdict"] != "pass":
        say("no", "verdict:%s%s" % (st["verdict"], ":" + st["reason"] if st["reason"] else ""))
    # the pass must have judged the code that lands: a full verification round after it (a review loop-back
    # walked Phase 4 and 5 again) means the visual check of that pass never ran
    check_at = check_head(c)[0] or ""
    if verify_at and check_at < verify_at:
        say("no", "check_before_verification:%s<%s" % (check_at or "-", verify_at))
    say("yes", "pass:check_%s" % c)

def write_plan(text):
    d = os.path.dirname(plan) or "."
    fd, tmp = tempfile.mkstemp(dir=d, prefix=".visual-findings-", suffix=".tmp")
    with os.fdopen(fd, "w", encoding="utf-8", newline="") as fh:
        fh.write(text)
    os.chmod(tmp, os.stat(plan).st_mode & 0o7777)
    os.replace(tmp, plan)

def at_section_end(block):
    # the plan with <block> as the last lines of ## Visual Evidence, everything else byte-identical
    offset = sum(len(l) + 1 for l in orig_lines[:ve_hi]) if ve_hi < len(orig_lines) else len(original)
    if ve_hi < len(orig_lines):
        return original[:offset].rstrip("\r\n") + nl + nl + block + nl + original[offset:]
    return original.rstrip("\r\n") + nl + nl + block

def utc_now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

# --- accept: the human's [W] in an interactive /craft:test (review R1-1) ----------------------------
if mode == "accept":
    # a slice held for touched pages has no block, and the human's [W] must still lift the lock (slice-120)
    is_slice = re.search(r"^> Slice-ID: *slice-\d+", "\n".join(blank_lines), re.M)
    if not has_visual_block() and not (is_slice and ui_match()[0] in ("touched", "unknown")):
        print("ACCEPT=none")
        print("REASON=no_visual_block")
        sys.exit(0)
    checks = rounds("Check", ve_lo, ve_hi) if ve_lo is not None else {}
    c = str(max(checks)) if checks else "-"
    stamp = utc_now()
    block = nl.join(["### Accepted — %s · by you ([W]) · check %s" % (stamp, c), "",
                     "- note · the epic check's findings accepted by the human; /craft:execute a5 asks on it"
                     if re.search(r"^> Epic-ID:", "\n".join(blank_lines), re.M) else
                     "- note · Phase 5 passed by the human after the last check; /craft:execute a3 lands the slice on it"]) + nl
    if ve_lo is not None:
        text = at_section_end(block)
    else:
        # no section yet: created where visual-measure.sh creates it — after ## Verification Evidence, else at the end
        new = "## Visual Evidence" + nl + nl + block
        vl, vh = section_bounds("Verification Evidence")
        if vl is not None and vh < len(orig_lines):
            at = sum(len(l) + 1 for l in orig_lines[:vh])
            text = original[:at] + new + nl + original[at:]
        else:
            text = original.rstrip("\r\n") + nl + nl + new
    write_plan(text)
    print("ACCEPT=written")
    print("CHECK=" + c)
    print("AT=" + stamp)
    sys.exit(0)

# --- gate: the lock before /craft:execute a5 (slice-117, D44 → Evidence) ------------------------------
if mode == "gate":
    VISUAL_FORMS = re.compile(r"passed \(check \d+\)|accepted by you \(\[W\]\)|Phase 5 by you \(\[W\]\)|no visible change \(released by you\)|no pages")
    out = {}
    def say(state, reason):
        print("GATE=" + state)
        print("REASON=" + reason)
        for k in ("CHECK", "COMMIT_AT"):
            print("%s=%s" % (k, out.get(k, "-")))
        for sid, ph in slices:
            print("SLICE=%s VISUAL=%s" % (sid, ph or "-"))
        sys.exit(0)
    # every slice's demo block and its `- Visual check:` line (a3 writes it when the slice lands)
    slices = []
    ul, uh = section_bounds("UX Demo Script")
    if ul is not None:
        for i in range(ul + 1, uh):
            line = blank_lines[i].rstrip("\r")
            m = re.match(r"### (slice-\d+) — ", line)
            if m:
                slices.append([m.group(1), None])
            elif slices and line.startswith("- Visual check: ") and slices[-1][1] is None:
                slices[-1][1] = line[len("- Visual check: "):].strip()
    if not has_visual_block():
        say("open", "no_visual_block")
    for sid, ph in slices:
        if not ph or not VISUAL_FORMS.fullmatch(ph):
            say("closed", "slice_unchecked:" + sid)
    try:
        r = subprocess.run(["git", "-C", project, "log", "-1", "--format=%ct", branch, "--", ".",
                            ":(exclude).claude/plans"], capture_output=True, text=True, timeout=30)
        ts = r.stdout.strip() if r.returncode == 0 else ""
    except Exception:
        ts = ""
    if not ts.isdigit():
        say("closed", "branch_unreadable:" + branch)
    commit_at = datetime.datetime.fromtimestamp(int(ts), datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    out["COMMIT_AT"] = commit_at
    hs = heads()
    if hs and hs[-1][1] == "Accepted":
        if hs[-1][3] >= commit_at:
            say("open", "accepted_by_human:%s" % hs[-1][3])
        say("closed", "accepted_older_than_branch:%s<%s" % (hs[-1][3], commit_at))
    st, c, _, _, _ = last_state()
    out["CHECK"] = c
    if st["verdict"] != "pass":
        say("closed", "verdict:%s%s" % (st["verdict"], ":" + st["reason"] if st["reason"] else ""))
    check_at = check_head(c)[0] or ""
    if check_at < commit_at:
        say("closed", "check_older_than_branch:%s<%s" % (check_at or "-", commit_at))
    say("open", "pass:check_%s" % c)

# --- append: parse the checker file, write the round ------------------------------------------------
run_no = int(run)
if ve_lo is None:
    die("no_visual_evidence_section")
all_runs = rounds("Run", ve_lo, ve_hi)
if run_no not in all_runs:
    die("run_not_found:%d" % run_no)
check_no = max(rounds("Check", ve_lo, ve_hi) or [0]) + 1

items, out_lines, findings = [], [], []
n = 0
with open(src, encoding="utf-8", errors="replace", newline="") as fh:
    raw_lines = fh.read().split("\n")
for raw in raw_lines:
    line = raw.rstrip("\r")
    if not line.strip():
        continue
    parts = line.split(SEP)
    head = parts[0]
    if head == "- finding" and len(parts) == 6 and parts[1] in ("Heavy", "Light") and re.fullmatch(NAME, parts[2]) \
            and re.fullmatch(WHERE, parts[3]) and parts[4].strip() and shot_ok(parts[5]):
        n += 1
        shot = "-" if parts[5] == "-" else "`%s`" % neutral(parts[5])
        text = "V%d-%d%s%s%s%s%s%s%s%s%s" % (check_no, n, SEP, parts[1], SEP, parts[2], SEP, parts[3], SEP,
                                           neutral(parts[4]), SEP + shot)
        items.append(("finding", [parts[1], parts[2], parts[3], parts[4], shot]))
        out_lines.append("- " + text)
        findings.append(text)
    elif head == "- dismissed" and len(parts) == 4 and re.fullmatch(NAME, parts[1]) and re.fullmatch(PLACE, parts[2]) \
            and parts[3].strip():
        items.append(("dismissed", parts[1:]))
        out_lines.append("- dismissed%s%s%s%s%s%s" % (SEP, parts[1], SEP, parts[2], SEP, neutral(parts[3])))
    elif head == "- note" and len(parts) >= 2 and SEP.join(parts[1:]).strip():
        items.append(("note", parts[1:]))
        out_lines.append("- note" + SEP + neutral(SEP.join(parts[1:])))
    elif head == "- cannot-run" and len(parts) >= 2 and SEP.join(parts[1:]).strip():
        reason = neutral(SEP.join(parts[1:]))
        items.append(("cannot-run", [reason]))
        out_lines.append("- cannot-run" + SEP + reason)
    else:
        items.append(("malformed", [line]))
        out_lines.append("- malformed" + SEP + neutral(line))

st = judge(items, measured_fails(run_no, ve_lo, ve_hi))
summary = {"pass": "%d Light, %d dismissed" % (st["light"], st["dismissed"]),
           "fail": st["reason"] or "", "cannot-run": st["reason"] or ""}[st["verdict"]]
out_lines.append("- verdict%s%s%s%s" % (SEP, st["verdict"], SEP, neutral(summary)))
if st["unanswered"]:
    out_lines.insert(-1, "- unanswered" + SEP + ", ".join(st["unanswered"]))

block = nl.join(["### Check %d — %s · run %d" % (check_no, utc_now(), run_no), ""] + out_lines) + nl
write_plan(at_section_end(block))

emit(st, check_no, run_no, findings, max(all_runs))
PY
