#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# ui-paths-state.sh — does a slice's diff touch a page its plan never names? (slice-120, D44 → Which slices)
#
# WHY ------------------------------------------------------------------------
# The visual check runs for a slice whose plan carries a `<!-- craft:visual -->` block. A plan that forgot the block
# landed unseen in an autopilot run, recorded as `no pages`, whatever its diff had changed. The stack-pack knows where a
# stack keeps its pages; this helper matches those paths against what the slice really changed. It is the one reader of
# a pack's UI declaration and of a plan's release line; scripts/visual-findings-state.sh `land` (the lock) and
# /craft:test 5a (the notice) act on its answer.
#
# WHAT -----------------------------------------------------------------------
#   ui-paths-state.sh declare  <pack-directory>
#   ui-paths-state.sh pack     --project <root>
#   ui-paths-state.sh match    --project <root> --plan <slice-plan> [--epic <epic-plan>]
#   ui-paths-state.sh releases --project <root> --epic <epic-plan>
#
# THE DECLARATION — the grammar, defined here and nowhere else. A pack's `references/ui.md` (the template:
# `ui.md.template`) carries, outside any example region (scripts/example-regions.sh), one marker line
# `<!-- craft:ui -->`, then — no blank or other line between — these lines:
#
#   - ui :: <glob>                    one or more; or a single `- ui :: none` — the stack has no pages
#   - not :: <glob>                   optional, any number: a path that matches an `ui` glob but is no page (mail, tests)
#   - assets :: <command> | none      once: what builds the pages' CSS / JS before a browser may judge them
#   - seed :: <path> | none           once: where the stack keeps the data a demo step needs (D44 → Test data)
#   - layout-test :: <tool> :: <how> | none     once: the stack's browser test tool, a recommendation, never installed
#
#   A glob is relative to the project root: `*` and `?` stay within one directory, `**` spans any number of them
#   (`**/x` matches `x` at the root too). A line of another shape, a missing or doubled line, a second marker, `none`
#   beside a glob, or an absolute / `..` path is MALFORMED.
#
# THE RELEASE LINE — in a slice plan's `## Test Strategy`, on a line of its own (at most one):
#
#   - no visible change :: <reason>
#
#   The human's word that the touched files change nothing one can see (a renamed variable in a view). It counts only
#   when the human saw it before the build: /craft:execute a1 logs every release of a plan still at `Status: planning`
#   (`releases`) into the epic plan's `## Autopilot Log`, after the plan gate and before any builder runs —
#
#     - <datetime> · ▶ · <epic-id> · no visible change released: <slice-id> — <reason>
#
#   and `match --epic` honours the line only with that entry, same slice, same reason. A line added or reworded later is
#   no release. Without `--epic` (an interactive run: the human is there and decides) the line is only reported.
#
# WHAT THE SLICE CHANGED: the project's uncommitted changes (`git status`, untracked files included; a rename counts both
# names) plus the files of every commit carrying the slice's `Slice: <slice-id>` footer. `.claude/` and `.craft/` never count.
#
# THE PACK: rules.md → `## Personality` → `Stack-Pack: <name>`, resolved to `<plugin>/skills/<name>/`, else
# `~/.claude/craft-personalities/<name>/`. A user's own pack may lack the declaration: then only the plan counts, as
# without a pack (D44). A declaration that is there but malformed, or a declared pack that is not found, is doubt.
#
# OUTPUT (stdout, exit 0)
#   declare / pack:
#     DECL=ok | none | no-pack | malformed    none: the pack has no references/ui.md
#     PACK=<name>                             `pack` only
#     UI=<glob> … NOT=<glob> … ASSETS=… SEED=… LAYOUT_TEST=…      only for DECL=ok
#     REASON=<r>                              for malformed (pack_not_found:<name>, or what is wrong)
#   match:
#     STATE=  covered     the plan names its pages (a visual block)
#             no-pack · no-declaration · no-surface (`- ui :: none`)     nothing to match: only the plan counts
#             untouched   no changed file is a page
#             released    pages touched, and the human released it before the build
#             touched     pages touched, no page named, no valid release — a lock holds this
#             unknown     doubt (malformed declaration, git unreadable, two release lines) — a lock holds this too
#     COUNT=<n>  FILE=<path> …               the touched pages, sorted
#     RELEASE=<reason>                       a release line the plan carries, valid or not
#     REASON=<r>                             release_line_not_logged (touched) · why (unknown)
#   releases:
#     RELEASE SLICE=<id> LOGGED=yes|no REASON=<reason>       one per active slice plan of the epic at `Status: planning`
#     RELEASE_COUNT=<n>
# Errors (stderr, nothing on stdout): exit 2 usage · exit 3 plan_unreadable / example_regions_unavailable / python3_not_found
#
# Read-only. Covered by scripts/test-ui-paths.sh.

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
usage() { echo "usage: ui-paths-state.sh declare <pack-dir> | pack --project <root> | match --project <root> --plan <slice-plan> [--epic <epic-plan>] | releases --project <root> --epic <epic-plan>" >&2; exit 2; }

MODE="${1:-}"; shift || true
PROJECT="" PLAN="" EPIC="" PACKDIR=""
case "$MODE" in
  declare) [[ $# -eq 1 && -d "$1" ]] || usage; PACKDIR="$1"; shift ;;
  pack|match|releases) ;;
  *) usage ;;
esac
while [[ $# -gt 0 ]]; do
  [[ $# -ge 2 ]] || usage
  case "$1" in
    --project) PROJECT="$2" ;;
    --plan) PLAN="$2" ;;
    --epic) EPIC="$2" ;;
    *) usage ;;
  esac
  shift 2
done
if [[ "$MODE" != declare ]]; then
  [[ -n "$PROJECT" && -d "$PROJECT" ]] || usage
  PROJECT="$(cd "$PROJECT" && pwd -P)"
fi
[[ "$MODE" != match || -n "$PLAN" ]] || usage
[[ "$MODE" != releases || -n "$EPIC" ]] || usage
for v in PLAN EPIC; do
  p="${!v}"; [[ -n "$p" ]] || continue
  [[ "$p" == /* ]] || p="$PROJECT/$p"
  [[ -f "$p" && -r "$p" ]] || { echo "ERROR=plan_unreadable:$p" >&2; exit 3; }
  printf -v "$v" '%s' "$p"
done
command -v python3 >/dev/null 2>&1 || { echo "ERROR=python3_not_found" >&2; exit 3; }

exec python3 - "$MODE" "$SCRIPT_DIR" "$PROJECT" "$PLAN" "$EPIC" "$PACKDIR" <<'PY'
import glob, os, re, subprocess, sys

mode, scripts, project, plan, epic, packdir = sys.argv[1:7]
MARKER = "<!-- craft:ui -->"
SINGLE = ("assets", "seed", "layout-test")

def blanked(path):
    r = subprocess.run(["bash", os.path.join(scripts, "example-regions.sh"), "blank", "markdown", path],
                       capture_output=True, text=True)
    if r.returncode != 0:
        sys.stderr.write("ERROR=example_regions_unavailable\n")
        sys.exit(3)
    return [l.rstrip("\r") for l in r.stdout.split("\n")]

def section(lines, title):
    inside, out = False, []
    for l in lines:
        if l.startswith("## "):
            inside = l.strip() == "## " + title
        elif inside:
            out.append(l)
    return out

def front(lines, key):
    for l in lines:
        if l.startswith("## "):
            break
        m = re.match(r"> %s: *(.*?) *$" % re.escape(key), l)
        if m:
            return m.group(1)
    return ""

# --- the declaration ------------------------------------------------------------------------------------
def declaration(d):
    """(state, reason, values) — state ok | none | malformed"""
    path = os.path.join(d, "references", "ui.md")
    if not os.path.isfile(path):
        return "none", "", {}
    lines = blanked(path)
    at = [i for i, l in enumerate(lines) if l.strip() == MARKER]
    if len(at) != 1:
        return "malformed", "marker_missing" if not at else "marker_doubled", {}
    v = {"ui": [], "not": [], "assets": [], "seed": [], "layout-test": []}
    for l in lines[at[0] + 1:]:
        if not l.strip():
            break
        m = re.fullmatch(r"- (ui|not|assets|seed|layout-test) :: (\S.*?)\s*", l)
        if not m:
            return "malformed", "line:" + l.strip()[:80], {}
        v[m.group(1)].append(m.group(2))
    if not v["ui"]:
        return "malformed", "no_ui_line", {}
    for k in SINGLE:
        if len(v[k]) != 1:
            return "malformed", ("no_%s_line" if not v[k] else "%s_doubled") % k, {}
    if "none" in v["ui"] and (len(v["ui"]) > 1 or v["not"]):
        return "malformed", "none_beside_a_glob", {}
    if v["layout-test"][0] != "none" and not re.fullmatch(r"\S.* :: \S.*", v["layout-test"][0]):
        return "malformed", "layout-test_without_how", {}
    for g in v["ui"] + v["not"] + [s for s in v["seed"] if s != "none"]:
        if g.startswith(("/", "~")) or ".." in g.split("/") or re.search(r"\s", g):
            return "malformed", "path:" + g, {}
    return "ok", "", v

def pack():
    """(name, directory or None)"""
    rules = os.path.join(project, ".claude", "project", "rules.md")
    if not os.path.isfile(rules):
        return "none", None
    for l in section(blanked(rules), "Personality"):
        m = re.search(r"Stack-Pack:\**\s*`?([A-Za-z0-9._-]+)`?", l)
        if m:
            name = m.group(1)
            if name == "none":
                return name, None
            for base in (os.path.join(os.path.dirname(scripts), "skills"),
                         os.path.expanduser("~/.claude/craft-personalities")):
                if os.path.isfile(os.path.join(base, name, "SKILL.md")):
                    return name, os.path.join(base, name)
            return name, None
    return "none", None

def emit_decl(state, reason, v):
    print("DECL=" + state)
    if state == "malformed":
        print("REASON=" + reason)
    if state == "ok":
        for g in v["ui"]:
            print("UI=" + g)
        for g in v["not"]:
            print("NOT=" + g)
        print("ASSETS=" + v["assets"][0])
        print("SEED=" + v["seed"][0])
        print("LAYOUT_TEST=" + v["layout-test"][0])

if mode == "declare":
    emit_decl(*declaration(packdir))
    sys.exit(0)

if mode == "pack":
    name, d = pack()
    if d:
        emit_decl(*declaration(d))
    elif name == "none":
        print("DECL=no-pack")
    else:
        print("DECL=malformed")
        print("REASON=pack_not_found:" + name)
    print("PACK=" + name)
    sys.exit(0)

# --- release lines and their log entries ----------------------------------------------------------------
def release_of(lines):
    """the reasons of the plan's release lines"""
    return [m.group(1) for l in section(lines, "Test Strategy")
            for m in [re.fullmatch(r"- no visible change :: (\S.*?)\s*", l)] if m]

def logged(sid):
    """the reasons the epic plan's log names for the slice"""
    lines = blanked(epic)
    eid = front(lines, "Epic-ID")
    pat = re.compile(r"- \S+ · ▶ · %s · no visible change released: %s — (\S.*?)\s*" % (re.escape(eid), re.escape(sid)))
    return [m.group(1) for l in section(lines, "Autopilot Log") for m in [pat.fullmatch(l)] if m]

if mode == "releases":
    ids = set(re.findall(r"slice-\d+", "\n".join(section(blanked(epic), "Slice Decomposition"))))
    n = 0
    for p in sorted(glob.glob(os.path.join(project, ".claude", "plans", "slice-*.md"))):
        lines = blanked(p)
        sid = front(lines, "Slice-ID")
        if sid not in ids or front(lines, "Status") != "planning":
            continue
        for reason in release_of(lines):
            print("RELEASE SLICE=%s LOGGED=%s REASON=%s" % (sid, "yes" if reason in logged(sid) else "no", reason))
            n += 1
    print("RELEASE_COUNT=%d" % n)
    sys.exit(0)

# --- match ----------------------------------------------------------------------------------------------
lines = blanked(plan)
rel = release_of(lines)

def done(state, files=(), reason=""):
    print("STATE=" + state)
    print("COUNT=%d" % len(files))
    for f in files:
        print("FILE=" + f)
    for r in rel:
        print("RELEASE=" + r)
    if reason:
        print("REASON=" + reason)
    sys.exit(0)

if any(l.strip() == "<!-- craft:visual -->" for l in section(lines, "Test Strategy")):
    done("covered")
name, d = pack()
if d is None:
    done("no-pack") if name == "none" else done("unknown", reason="pack_not_found:" + name)
state, why, v = declaration(d)
if state == "none":
    done("no-declaration")
if state == "malformed":
    done("unknown", reason="declaration_malformed:" + why)
if v["ui"] == ["none"]:
    done("no-surface")

def rx(g):
    out, i = "", 0
    while i < len(g):
        if g.startswith("**/", i):
            out += "(?:[^/]+/)*"; i += 3
        elif g.startswith("**", i):
            out += ".*"; i += 2
        elif g[i] == "*":
            out += "[^/]*"; i += 1
        elif g[i] == "?":
            out += "[^/]"; i += 1
        else:
            out += re.escape(g[i]); i += 1
    return re.compile(out)

def git(*a):
    r = subprocess.run(["git", "-C", project, "-c", "core.fsmonitor=false", *a], capture_output=True, timeout=60)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.decode("utf-8", "replace").strip()[:120])
    return r.stdout.decode("utf-8", "surrogateescape")

sid = front(lines, "Slice-ID")
try:
    prefix = git("rev-parse", "--show-prefix").rstrip("\n")
    changed = set()
    parts = git("status", "--porcelain=v1", "-z", "--untracked-files=all", "--", ".").split("\0")
    i = 0
    while i < len(parts):
        if parts[i]:
            changed.add(parts[i][3:])
            if parts[i][0] in "RC" or parts[i][1] in "RC":
                i += 1
                changed.add(parts[i])
        i += 1
    if re.fullmatch(r"slice-\d+", sid):
        head = subprocess.run(["git", "-C", project, "rev-parse", "-q", "--verify", "HEAD"], capture_output=True)
        if head.returncode == 0:
            changed.update(git("log", "--format=", "--name-only", "-z", "--no-renames", "-E",
                               "--grep=^Slice: %s$" % sid, "HEAD").replace("\n", "").split("\0"))
except Exception as e:
    done("unknown", reason="git_unreadable:%s" % (str(e) or type(e).__name__).replace("\n", " "))
# git names paths from the repository's root; the globs count from the project's
changed = {c[len(prefix):] for c in changed if c and c.startswith(prefix)}
ui, no = [rx(g) for g in v["ui"]], [rx(g) for g in v["not"]]
hits = sorted(f.encode("utf-8", "surrogateescape").decode("utf-8", "replace").replace("\n", " ") for f in changed
              if not f.startswith((".claude/", ".craft/"))
              and any(r.fullmatch(f) for r in ui) and not any(r.fullmatch(f) for r in no))
if not hits:
    done("untouched")
if len(rel) > 1:
    done("unknown", hits, "release_line_doubled")
if rel and epic:
    if rel[0] in logged(sid):
        done("released", hits)
    done("touched", hits, "release_line_not_logged")
done("touched", hits)
PY
