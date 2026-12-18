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
# Errors (stderr, no VERDICT=): exit 2 usage; exit 3 plan not found / not writable, no `## Visual Evidence`, no
# `### Run <r>` in it, the checker file unreadable. Example regions are scripts/example-regions.sh's answer (a
# round in a fence is an example). It never removes a file (D34): the plan is rewritten through a temp file and an
# atomic rename.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() { echo "usage: visual-findings-state.sh append --project <root> --plan <plan> --run <r> --from <file> | state --project <root> --plan <plan>" >&2; exit 2; }

MODE="${1:-}"; shift || true
case "$MODE" in append|state) ;; *) usage ;; esac
PROJECT="" PLAN="" RUN="" FROM=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) PROJECT="${2:-}"; shift 2 ;;
    --plan) PLAN="${2:-}"; shift 2 ;;
    --run) RUN="${2:-}"; shift 2 ;;
    --from) FROM="${2:-}"; shift 2 ;;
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
PROJECT="$(cd "$PROJECT" && pwd -P)"
case "$PLAN" in /*) ;; *) PLAN="$PROJECT/$PLAN" ;; esac
[[ -f "$PLAN" ]] || { echo "ERROR=plan_not_found:$PLAN" >&2; exit 3; }
[[ "$MODE" == state || -w "$PLAN" ]] || { echo "ERROR=plan_not_writable:$PLAN" >&2; exit 3; }
command -v python3 >/dev/null 2>&1 || { echo "ERROR=python3_not_found" >&2; exit 3; }

BLANKED="$(mktemp)"
trap 'rm -f "$BLANKED"' EXIT
bash "$SCRIPT_DIR/example-regions.sh" blank markdown "$PLAN" > "$BLANKED" 2>/dev/null \
  || { echo "ERROR=example_regions_unavailable" >&2; exit 3; }

python3 - "$MODE" "$PROJECT" "$PLAN" "$BLANKED" "$RUN" "$FROM" <<'PY'
import datetime, os, re, sys, tempfile

mode, project, plan, blanked, run, src = sys.argv[1:7]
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

# --- state: the last checker round, its verdict derived again ---------------------------------------
if mode == "state":
    if ve_lo is None:
        emit(dict(verdict="none", reason="no_visual_evidence", heavy=0, light=0, dismissed=0, malformed=0,
                  unanswered=[]), "-", "-", [])
        sys.exit(0)
    checks = rounds("Check", ve_lo, ve_hi)
    runs = rounds("Run", ve_lo, ve_hi)
    latest = max(runs) if runs else "-"
    if not checks:
        emit(dict(verdict="none", reason="no_check_round", heavy=0, light=0, dismissed=0, malformed=0,
                  unanswered=[]), "-", "-", [], latest)
        sys.exit(0)
    c = max(checks)
    head = next(blank_lines[i] for i in range(ve_lo, ve_hi) if re.match(r"### Check %d — " % c, blank_lines[i]))
    m = re.search(r" · run (\d+)\s*$", head.rstrip("\r"))
    run_no = int(m.group(1)) if m else None
    if run_no and runs and run_no < latest:
        # a later measure that no check followed: the last check speaks for an earlier page state, never for now
        emit(dict(verdict="none", reason="stale_check:%d<%d" % (run_no, latest), heavy=0, light=0, dismissed=0,
                  malformed=0, unanswered=[]), c, run_no, [], latest)
        sys.exit(0)
    items, findings = [], []
    for i in checks[c]:
        line = blank_lines[i].rstrip("\r")
        if not line.strip():
            continue
        parts = line.split(SEP)
        if re.fullmatch(r"- V%d-\d+" % c, parts[0]) and len(parts) == 6 and parts[1] in ("Heavy", "Light") \
                and re.fullmatch(NAME, parts[2]) and re.fullmatch(WHERE, parts[3]) and parts[4].strip():
            items.append(("finding", parts[1:]))
            findings.append(line[2:])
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
    emit(judge(items, fails), c, run_no if run_no else "-", findings, latest)
    sys.exit(0)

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

stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
block = nl.join(["### Check %d — %s · run %d" % (check_no, stamp, run_no), ""] + out_lines) + nl

# insert at the end of ## Visual Evidence, everything else byte-identical
offset = sum(len(l) + 1 for l in orig_lines[:ve_hi]) if ve_hi < len(orig_lines) else len(original)
if ve_hi < len(orig_lines):
    before = original[:offset].rstrip("\r\n")
    text = before + nl + nl + block + nl + original[offset:]
else:
    text = original.rstrip("\r\n") + nl + nl + block

d = os.path.dirname(plan) or "."
fd, tmp = tempfile.mkstemp(dir=d, prefix=".visual-findings-", suffix=".tmp")
with os.fdopen(fd, "w", encoding="utf-8", newline="") as fh:
    fh.write(text)
os.chmod(tmp, os.stat(plan).st_mode & 0o7777)
os.replace(tmp, plan)

emit(st, check_no, run_no, findings, max(all_runs))
PY
