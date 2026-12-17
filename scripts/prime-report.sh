#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# prime-report.sh — /craft:prime's deterministic checks, one call, the finished status lines (slice-094, epic-007).
#
# WHY ------------------------------------------------------------------------
# /craft:prime ran about ten helpers one by one and mapped their key=value output to status lines from
# ~40 KB of prose rules it injected into every session (design record: .claude/project/design/lean-prime.md).
# Those mapping rules are code, not judgment: this helper runs the helpers, maps their output and prints the
# status lines in prime's Output Format, plus one ACTION= line for every question or abort the agent must
# handle. The agent keeps what only it can do: the context-mode probe (an MCP call — passed in), the project
# summary, the Rules <-> State drift check (a judgment over free-form rules) and the baseline load. The active-slice
# section and the recommended next action (prime steps 6–8) are deterministic too, and printed here (slice-095).
#
# It WRITES NOTHING (only a mktemp file and directory of its own, removed on exit). Every offer that writes (read-only context, .gitignore, statusline) stays Level 1: this
# helper names it as an ACTION= line; the agent asks, and runs the named helper's --apply only on a yes.
# It carries NO COPY of another helper's values: the model values are read from model-defaults.md, the budget
# from usage-state.sh, the flow mode from flow-state.sh — at run time. It holds the profile's enums for prime
# (references/prime.md step 4d states them in prose: the reference copy a human reads, slice-096).
#
# WHAT -----------------------------------------------------------------------
#   prime-report.sh --project <root> --plugin-root <dir> --context-mode <version|ok|missing>
#
#   --project       the project root (default CLAUDE_PROJECT_DIR, else the cwd).
#   --plugin-root   the running plugin's root, i.e. ${CLAUDE_PLUGIN_ROOT}. May be empty ("") when unresolved.
#   --context-mode  the agent's ctx_stats probe: its version, `ok` (answered, no version), or `missing`.
#
# Helpers, model-defaults.md, agents/ and skills/ resolve first under --plugin-root, else under the project
# root — the latter ONLY when <project>/.claude-plugin/plugin.json names `craft` (CRAFT's own source repo:
# never run a same-named script from another project — prime's guard since step 5c).
#
# OUTPUT (stdout), in prime's Output Format order. Three kinds of line:
#   <status line>    a line of the block, printed exactly as the agent relays it (✓ / · / ⚠, sub-lines indented
#                    two spaces). Relay unchanged.
#   SLOT=<name>      where the agent puts a line only it can write: project (the "✓ Project:" line), drift (the
#                    Rules <-> State drift check), baseline ("✓ Senior-Developer baseline loaded"). Never relayed.
#   The block ends with the slice section, relayed like the status lines: a blank line, "Active slices:" with one
#   "  → slice-NNN …" line per slice plan (at most 8 — the rest fold into "  + N more slices …"), or "No active
#   slices."; "Open epics:" with one line per epic plan (entries landed, via epic-entry-link.sh resolve); the ⚠ lines
#   (unreadable plan, invalid stale threshold, stale slice, handoff) and ⛔ lines (blocked); a blank line and the
#   recommendation — "Recommended next: …", or "Multiple active slices — …". The phase label comes from Status
#   through commands/status.md -> Phase label (bound by the harness: `--labels` prints this script's map).
#   ACTION=<id> ANCHOR=<anchor>
#                    after the block: something the agent must ask or do. <anchor> names the section of
#                    references/prime.md that says how (its `<!-- craft:anchor <anchor> -->` line; bound by the harness). Followed by zero or more
#   DATA=<id> <KEY>=<value>      its data, the value running to the end of the line (it may hold spaces).
#
#   ACTION ids:
#     abort-missing-tools     (tool-health)            the block is NOT printed — only the "✗ <message>" lines,
#                                                       every missing tool at once; prime stops. Exit 20.
#     offer-readonly-apply    (read-only-context)      DATA HELPER
#     offer-gitignore-apply   (local-state-gitignore)  DATA HELPER, PATHS
#     print-cleanup-hint      (delete-safe)            DATA CMD — print it after the block as its own code block
#     offer-statusline-apply  (statusline-tap)         DATA HELPER, SETTINGS, SETTINGS_EXISTS, CURRENT, PROPOSED, REFRESH
#     offer-secrets-setup     (secrets-setup)          DATA HELPER, MISSING (secret-files and/or dev-access, space-separated)
#
# EXIT: 0 report printed · 20 missing tools (abort) · 2 usage error (ERROR= on stderr).
#
# bash: scripts/ may use bash >= 5 (rules.md -> Bash baseline), but everything up to the missing-tools abort must
# still PARSE and run under /bin/bash 3.2 — that abort is how an old bash is reported (the harness runs it under 3.2).
#
#   prime-report.sh --labels   prints the Status -> label and Phase -> name maps (STATUS <s>=… / PHASE <n>=…).
#
# Test-only overrides: CRAFT_TEST_MISSING — space-separated tool names (agent-browser git gh bash) treated as
# missing from PATH; CRAFT_TEST_TODAY — the date (YYYY-MM-DD) the stale check counts from. Harness: scripts/test-prime-report.sh.

set -uo pipefail

usage() { echo "ERROR=usage: prime-report.sh --project <root> --plugin-root <dir> --context-mode <version|ok|missing>" >&2; exit 2; }

# The slice section's python (prime steps 6–8), read like PY_SRC below — bash 3.2 must parse this file.
IFS= read -r -d '' PY_SLICES <<'PYSL'
import os, re, sys, datetime

# Status -> phase label and Phase number -> name: bound to commands/status.md -> "Phase label" (both tables) by
# scripts/test-prime-report.sh in both directions (`--labels` prints them). Change them there and here together.
STATUS_LABEL = {
    "planning": (3, "Plan"), "implementing": (4, "Build"), "testing": (5, "Test"), "review": (6, "Recap"),
    "refactoring": (7, "Refactor"), "reviewing": (8, "Review"), "committing": (9, "Commit"),
    "committed": (9, "Commit ✓"),
}
PHASE_NAME = {1: "Brainstorm", 2: "Alignment", 3: "Plan", 4: "Build", 5: "Test", 6: "Recap", 7: "Refactor",
              8: "Review", 9: "Commit"}
DEFAULT_STALE = 7      # prime step 7 / status.md: days, overridable in rules.md -> Self-Verification Settings
MAX_SLICE_LINES = 8    # more slices collapse into "+ N more slices" (prime: keep the block under 20 lines)

if sys.argv[1] == "labels":
    for st, (n, name) in STATUS_LABEL.items():
        print("STATUS %s=Phase %d (%s)" % (st, n, name))
    for n, name in sorted(PHASE_NAME.items()):
        print("PHASE %d=%s" % (n, name))
    sys.exit(0)

project, sl_dir, today_s, err = sys.argv[1:5]
L = [""]
if err:
    print("")
    print("⚠ Active-slice scan incomplete: %s" % err)
    sys.exit(0)
def iso(s):
    return datetime.datetime.strptime(s, "%Y-%m-%d").date()   # any python3 (fromisoformat needs 3.7)

try:
    today = iso(today_s)
except ValueError:
    today = datetime.date.today()

def read_lines(path):
    with open(path, encoding="utf-8", errors="replace") as fh:
        return [l.rstrip("\r") for l in fh.read().splitlines()]

def frontmatter(lines):
    fm = {}
    for line in lines:
        if line.startswith("## "):
            break
        m = re.match(r'^>\s*([A-Za-z][A-Za-z -]*?):\s*(.*?)\s*$', line)
        if m and m.group(1) not in fm:
            fm[m.group(1)] = m.group(2)
    return fm

def subtasks(lines):
    done = total = 0
    inside = False
    for line in lines:
        if line.startswith("## "):
            inside = line[3:].strip() == "Sub-Tasks"
            continue
        if inside:
            m = re.match(r'^\s*[-*]\s+\[([ xX])\]', line)
            if m:
                total += 1
                done += m.group(1) in "xX"
    return done, total

def label(status, phase_raw, blocked_status):
    st = blocked_status if status == "blocked" and blocked_status in STATUS_LABEL else status
    if st in STATUS_LABEL:
        n, name = STATUS_LABEL[st]
        return n, "Phase %d (%s)" % (n, name)
    try:
        n = int(phase_raw)
    except (TypeError, ValueError):
        n = None
    return n, "Phase %s (%s) · %s" % (n if n is not None else "?", PHASE_NAME.get(n, "?"), status or "?")

def exists_as(ident, sub):
    d = os.path.join(project, sub)
    return os.path.isdir(d) and any(f.startswith(ident + "-") and f.endswith(".md") for f in os.listdir(d))

# the stale threshold (rules.md -> ## Self-Verification Settings -> Stale slice threshold)
threshold, bad_threshold = DEFAULT_STALE, None
rules = os.path.join(sl_dir, ".rules")
if os.path.exists(rules):
    inside = False
    for line in read_lines(rules):
        if line.startswith("## "):
            inside = line[3:].strip().startswith("Self-Verification Settings")
            continue
        m = re.match(r'^\s*[-*]\s+\*{0,2}Stale slice threshold:\*{0,2}\s*(.*?)\s*$', line) if inside else None
        if m:
            mm = re.match(r'^(\d+)\s*days?$', m.group(1))
            if mm:
                threshold = int(mm.group(1))
            else:
                bad_threshold = m.group(1)

slices, epics, unreadable = [], [], []
for name in sorted(os.listdir(sl_dir)):
    if name.startswith(".") or not name.endswith((".md", ".md.unreadable")):
        continue
    if name.endswith(".unreadable"):
        unreadable.append(name[:-len(".unreadable")])
        continue
    lines = read_lines(os.path.join(sl_dir, name))
    fm = frontmatter(lines)
    head = next((l for l in lines if re.match(r'^#\s+(Slice|Epic)\b', l)), None)
    sid, eid = fm.get("Slice-ID", ""), fm.get("Epic-ID", "")
    if head is None or not (re.fullmatch(r'slice-\d+', sid) or re.fullmatch(r'epic-\d+', eid)):
        unreadable.append(name)
        continue
    tm = re.match(r'^#\s+(?:Slice|Epic)\s+\S+\s+—\s+(.+?)\s*$', head)
    title = tm.group(1) if tm else name[:-3]
    if re.fullmatch(r'epic-\d+', eid) and not re.fullmatch(r'slice-\d+', sid):
        entries = landed = ignored = 0
        nxt, ok = None, False
        res = os.path.join(sl_dir, name + ".resolve")
        if os.path.exists(res):
            for line in read_lines(res):
                if line.startswith("SLICE="):
                    entries += 1
                    st = re.search(r'\bSTATE=(\S+)', line)
                    en = re.search(r'\bENTRY=(.+)$', line)
                    st = st.group(1) if st else ""
                    landed += st == "landed"
                    if nxt is None and st in ("unlinked", "missing") and en:
                        nxt = en.group(1)
                elif line.startswith("ENTRY_COUNT="):
                    ok = True
                elif line.startswith("IGNORED_COUNT="):
                    v = line.split("=", 1)[1]
                    ignored = int(v) if v.isdigit() else 1   # unreadable count: doubt means not complete
        epics.append({"id": eid, "title": title, "ok": ok, "entries": entries, "landed": landed, "next": nxt, "ignored": ignored})
        continue
    status = fm.get("Status", "")
    n, lab = label(status, fm.get("Phase"), fm.get("Blocked-status", ""))
    done, total = subtasks(lines)
    try:
        days = (today - iso(fm.get("Started", ""))).days
    except ValueError:
        days = None
    s = {"id": sid, "title": title, "n": n, "label": lab, "done": done, "total": total, "days": days,
         "started": fm.get("Started", ""), "handoff": fm.get("Handoff active", "").lower() == "yes",
         "blocked": status == "blocked"}
    if s["blocked"]:
        on, kind = fm.get("Blocked-on", "") or "?", fm.get("Blocker-type", "") or "?"
        s["on"], s["kind"] = on, kind
        resolvable = kind == "prerequisite-work" and re.fullmatch(r'(slice|epic)-\d+', on)
        s["landed"] = bool(resolvable) and exists_as(on, ".claude/project/slices")
        s["orphan"] = bool(resolvable) and not s["landed"] and not exists_as(on, ".claude/plans")
    s["stale"] = days is not None and days > threshold and n != 9
    slices.append(s)

def slice_line(s):
    line = '  → %s "%s" — %s, %d/%d sub-tasks done' % (s["id"], s["title"], s["label"], s["done"], s["total"])
    if s["handoff"]:
        line += "  ⊹ handoff"
    if s["blocked"]:
        line += "  ⛔ blocked → %s (%s)" % (s["on"], s["kind"]) + (" · ⚠ orphan" if s["orphan"] else "")
    return line

if slices:
    L.append("Active slices:")
    shown = slices
    if len(slices) > MAX_SLICE_LINES:
        newest = sorted(slices, key=lambda s: (s["started"], s["id"]), reverse=True)[:MAX_SLICE_LINES]
        shown = [s for s in slices if s in newest]
    L += [slice_line(s) for s in shown]
    if len(shown) < len(slices):
        L.append("  + %d more slices (run /craft:status for full list)" % (len(slices) - len(shown)))
else:
    L.append("No active slices.")
if epics:
    L.append("Open epics:")
    for e in epics:
        tail = "%d/%d entries landed" % (e["landed"], e["entries"]) if e["ok"] else "entries could not be read"
        if e["ok"] and e["ignored"]:
            tail += " · %d line(s) not read as entries" % e["ignored"]
        L.append('  → %s "%s" — %s' % (e["id"], e["title"], tail))
L += ["⚠ slice plan %s unreadable — skipping" % u for u in unreadable]
if bad_threshold is not None:
    L.append("⚠ rules.md: Stale slice threshold '%s' is not a number of days — using %d" % (bad_threshold, DEFAULT_STALE))
stale = [s for s in slices if s["stale"]]
L += ["⚠ %s untouched for %d days — resume or discard?" % (s["id"], s["days"]) for s in stale]
blocked = [s for s in slices if s["blocked"]]
for s in blocked:
    tail = " · ⚠ orphan" if s["orphan"] else ""
    if s["landed"]:
        tail = " — the prerequisite has landed; /craft:unblock may just confirm"
    L.append("⛔ %s blocked on %s (%s)%s." % (s["id"], s["on"], s["kind"], tail))

# prime step 8: the first matching case decides; blocked (3) co-fires with one / several workable slices (4 / 5)
handoff = [s for s in slices if s["handoff"]]
workable = [s for s in slices if not s["blocked"]]
if handoff:
    L.append("⚠ Handoff waiting for %s — a previous session ended with /craft:handoff." % handoff[0]["id"])
    rec = "/craft:continue %s → the handoff summary will be loaded." % handoff[0]["id"]
elif stale:
    rec = "resolve stale %s (resume or /craft:abort) before continuing" % stale[0]["id"]
elif blocked and not workable:
    rec = "/craft:unblock %s → resume | re-plan | abort (or resolve the prerequisite)." % blocked[0]["id"]
elif len(workable) == 1:
    s = workable[0]
    rec = "continue %s (Phase %s) → /craft:continue to resume" % (s["id"], s["n"] if s["n"] is not None else "?")
elif workable:
    rec = None
    L += ["", "Multiple active slices — pick one to focus: /craft:continue <slice-NNN>"]
else:
    rec = "/craft:plan <feature-name> to start a new slice"
    for e in epics:
        if e["ok"] and e["next"]:
            rec = "/craft:plan %s → plans %s's next entry" % (e["next"], e["id"])
            break
        if e["ok"] and e["entries"] and e["landed"] == e["entries"] and not e["ignored"]:
            rec = "/craft:commit → closes %s (every entry landed)" % e["id"]
            break
if rec is not None:
    L += ["", "Recommended next: " + rec]
print("\n".join(L))
PYSL

PROJECT="${CLAUDE_PROJECT_DIR:-$PWD}"
PLUGIN_ROOT=""
PLUGIN_ROOT_SET=no
CTX=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project)      [[ $# -ge 2 ]] || usage; PROJECT="$2"; shift 2 ;;
    --plugin-root)  [[ $# -ge 2 ]] || usage; PLUGIN_ROOT="$2"; PLUGIN_ROOT_SET=yes; shift 2 ;;
    --context-mode) [[ $# -ge 2 ]] || usage; CTX="$2"; shift 2 ;;
    --labels)       LABELS=yes; shift ;;
    *) usage ;;
  esac
done
if [[ "${LABELS:-no}" == yes ]]; then python3 -c "$PY_SLICES" labels; exit $?; fi
[[ "$PLUGIN_ROOT_SET" == yes && -n "$CTX" ]] || usage
[[ -d "$PROJECT" ]] || { echo "ERROR=project_not_found:$PROJECT" >&2; exit 2; }
PROJECT="$(cd "$PROJECT" && pwd)"
[[ -n "$PLUGIN_ROOT" && ! -d "$PLUGIN_ROOT" ]] && PLUGIN_ROOT=""
[[ -n "$PLUGIN_ROOT" ]] && PLUGIN_ROOT="$(cd "$PLUGIN_ROOT" && pwd)"   # absolute: a helper may run after a cd

kv() { printf '%s\n' "$2" | sed -n "s/^$1=//p" | head -n 1; }   # kv <KEY> <text> — the first KEY= value
has_python=no; command -v python3 >/dev/null 2>&1 && has_python=yes

IS_CRAFT_REPO=no
if [[ -f "$PROJECT/.claude-plugin/plugin.json" && "$has_python" == yes ]]; then
  python3 - "$PROJECT/.claude-plugin/plugin.json" <<'PY' 2>/dev/null && IS_CRAFT_REPO=yes
import json, sys
sys.exit(0 if json.load(open(sys.argv[1])).get("name") == "craft" else 1)
PY
fi

# resolve <relative path> — under the plugin root, else (CRAFT's repo only) under the project root
resolve() {
  if [[ -n "$PLUGIN_ROOT" && -e "$PLUGIN_ROOT/$1" ]]; then printf '%s\n' "$PLUGIN_ROOT/$1"; return 0; fi
  if [[ "$IS_CRAFT_REPO" == yes && -e "$PROJECT/$1" ]]; then printf '%s\n' "$PROJECT/$1"; return 0; fi
  return 1
}

BLANKED=""; SL_DIR=""
cleanup() { [[ -n "$BLANKED" ]] && rm -f "$BLANKED"; [[ -n "$SL_DIR" ]] && rm -rf "$SL_DIR"; return 0; }
trap cleanup EXIT

BLOCK=()     # the block's lines, in order
ACTIONS=()   # ACTION= / DATA= lines, printed after the block
out()    { BLOCK+=("$1"); }
action() { ACTIONS+=("ACTION=$1 ANCHOR=$2"); }
data()   { ACTIONS+=("DATA=$1 $2=$3"); }

# ---- Tool health (prime Pre-flight Step 1) -----------------------------------------------------------
is_missing() {
  case " ${CRAFT_TEST_MISSING:-} " in *" $1 "*) return 0 ;; esac
  command -v "$1" >/dev/null 2>&1 || return 0
  return 1
}
# The toolchain helper runs first: agent-browser's install command, source and minimum are its constants
# (slice-111), so the missing-tools lines below take them from its output instead of carrying a copy.
TC_OUT=""; TC_EXIT=""; TC_INCOMPLETE=""; TC_MSGS=()
if is_missing bash; then
  TC_MSGS+=("bash is required — none found on PATH. Install a current bash (see the CRAFT README → Requirements).")
elif TC_HELPER="$(resolve scripts/check-toolchain.sh)"; then
  TC_OUT="$(bash "$TC_HELPER" --project "$PROJECT" 2>/dev/null)"; TC_EXIT=$?
  TC_STATUS="$(kv STATUS "$TC_OUT")"
  if [[ "$TC_EXIT" == 20 ]]; then
    if [[ "$(kv BASH "$TC_OUT")" == too-old ]]; then
      msg="bash ≥ $(kv BASH_MIN "$TC_OUT") is required (found $(kv BASH_VERSION "$TC_OUT") at $(kv BASH_PATH "$TC_OUT"))."
      if [[ -n "$(kv BASH_OFF_PATH "$TC_OUT")" ]]; then msg+=" $(kv PATH_REMEDY "$TC_OUT")."
      else msg+=" Install: \`$(kv INSTALL_BASH "$TC_OUT")\`."; fi
      TC_MSGS+=("$msg")
    fi
    [[ "$(kv PYTHON3 "$TC_OUT")" == missing ]] && TC_MSGS+=("python3 is required. Install: \`$(kv INSTALL_PYTHON3 "$TC_OUT")\`.")
  elif [[ "$TC_EXIT" == 2 ]]; then TC_INCOMPLETE="the helper reported a usage error"
  elif [[ -z "$TC_STATUS" ]]; then TC_INCOMPLETE="the helper printed no STATUS= line"
  fi
else
  TC_INCOMPLETE="scripts/check-toolchain.sh not found"
fi

MISSING_MSGS=()
[[ "$CTX" == missing ]] && MISSING_MSGS+=("context-mode is required. Install via \`claude /plugin install context-mode@claude-plugins-official\`. See https://code.claude.com/docs/en/plugins for help.")
if is_missing agent-browser; then
  ab_install="$(kv INSTALL_AGENT_BROWSER "$TC_OUT")"; ab_source="$(kv AGENT_BROWSER_SOURCE "$TC_OUT")"
  if [[ -n "$ab_install" && -n "$ab_source" ]]; then
    MISSING_MSGS+=("agent-browser is required. Install: \`$ab_install\`. Source: $ab_source")
  else
    MISSING_MSGS+=("agent-browser is required. Install commands unavailable (the toolchain check did not run) — see the CRAFT README → Requirements.")
  fi
fi
is_missing git && MISSING_MSGS+=("git is required. macOS: \`brew install git\`. Linux: use your distro package manager. Windows: https://git-scm.com/downloads")
is_missing gh && MISSING_MSGS+=("gh (GitHub CLI) is required. macOS: \`brew install gh\`. Linux: see https://github.com/cli/cli#installation")
[[ ${#TC_MSGS[@]} -gt 0 ]] && MISSING_MSGS+=("${TC_MSGS[@]}")

if [[ ${#MISSING_MSGS[@]} -gt 0 ]]; then
  for m in "${MISSING_MSGS[@]}"; do printf '✗ %s\n' "$m"; done
  note="$(kv INSTALL_NOTE "$TC_OUT")"; [[ -n "$note" ]] && printf '  %s\n' "$note"
  printf 'ACTION=abort-missing-tools ANCHOR=tool-health\n'
  exit 20
fi

version_of() {   # version_of <tool> — the version word of `<tool> --version`, or nothing
  local line; line="$("$1" --version 2>/dev/null | head -n 1)" || return 0
  case "$1" in
    git|gh) printf '%s' "$(printf '%s\n' "$line" | awk '{print $3}')" ;;
    *)      printf '%s' "$(printf '%s\n' "$line" | awk '{print $NF}')" ;;
  esac
}
tool() { local v="$2"; [[ -n "$v" ]] && printf '%s ✓ (%s)' "$1" "$v" || printf '%s ✓' "$1"; }

# ---- Plugin version (5b) and runtime drift (5c) -----------------------------------------------------
out "SLOT=project"
manifest=""
if [[ -n "$PLUGIN_ROOT" && -f "$PLUGIN_ROOT/.claude-plugin/plugin.json" ]]; then manifest="$PLUGIN_ROOT/.claude-plugin/plugin.json"
elif [[ -f "$PROJECT/.claude-plugin/plugin.json" ]]; then manifest="$PROJECT/.claude-plugin/plugin.json"; fi
if [[ -z "$manifest" ]]; then out "⚠ CRAFT plugin version unknown — plugin.json not found"
else
  ver="$(python3 -c 'import json,sys; v=json.load(open(sys.argv[1])).get("version"); print(v if isinstance(v,str) and v else "")' "$manifest" 2>/dev/null)"
  [[ -n "$ver" ]] && out "✓ CRAFT plugin v$ver" || out "⚠ CRAFT plugin version unknown — plugin.json malformed"
fi

if [[ "$IS_CRAFT_REPO" == yes ]]; then
  if [[ -z "$PLUGIN_ROOT" ]]; then out "⚠ Plugin runtime drift check incomplete: the plugin root is unresolved"
  elif ! DR_HELPER="$(resolve scripts/check-plugin-cache-drift.sh)"; then out "⚠ Plugin runtime drift check incomplete: scripts/check-plugin-cache-drift.sh not found"
  else
    DR_OUT="$(bash "$DR_HELPER" --project "$PROJECT" --plugin-root "$PLUGIN_ROOT" 2>&1)"
    case "$(kv STATUS "$DR_OUT")" in
      in-sync) [[ "$(kv RUNTIME "$DR_OUT")" == working-tree ]] && out "✓ Plugin runtime = working tree (loaded in place)" || out "✓ Plugin runtime = working tree" ;;
      diverged)
        n="$(kv DIFF_COUNT "$DR_OUT")"
        list="$(printf '%s\n' "$DR_OUT" | sed -n 's/^DIFF=//p' | head -n 3 | paste -sd ',' - | sed 's/,/, /g')"
        [[ "${n:-0}" -gt 3 ]] && list+=", …"
        out "⚠ Plugin runtime ≠ working tree — $n file(s) differ ($list); this session runs the plugin at $PLUGIN_ROOT. To run the working tree: restart with claude --plugin-dir $PROJECT, or release (bump version + push), then /craft:upgrade." ;;
      not-dev-repo) ;;
      *) r="$(kv REASON "$DR_OUT")"; [[ -z "$r" ]] && r="$(kv ERROR "$DR_OUT")"; [[ -z "$r" ]] && r="no STATUS= line"
         out "⚠ Plugin runtime drift check incomplete: $r" ;;
    esac
  fi
fi
out "SLOT=drift"

# ---- Tools line --------------------------------------------------------------------------------------
ctx_part="context-mode ✓"; [[ "$CTX" != ok ]] && ctx_part="context-mode ✓ ($CTX)"
if [[ -n "$TC_INCOMPLETE" ]]; then bp="bash ?"; pp="python3 ?"
else bp="$(tool bash "$(kv BASH_VERSION "$TC_OUT")")"; pp="$(tool python3 "$(kv PYTHON3_VERSION "$TC_OUT")")"; fi
ab_status="$(kv AGENT_BROWSER "$TC_OUT")"; ab_version="$(kv AGENT_BROWSER_VERSION "$TC_OUT")"
[[ -z "$ab_status" ]] && ab_version="$(version_of agent-browser)"
out "✓ Tools: $ctx_part, $(tool agent-browser "$ab_version"), $(tool git "$(version_of git)"), $(tool gh "$(version_of gh)"), $bp, $pp"
[[ "$TC_EXIT" == 10 ]] && out "  · Hook bash: $(kv HOOK_REMEDY "$TC_OUT")"
# agent-browser below the minimum, or unreadable: a warning, never an abort (slice-111) — only the browser check needs it.
case "$ab_status" in
  too-old) out "  ⚠ agent-browser $ab_version is older than $(kv AGENT_BROWSER_MIN "$TC_OUT") — the browser check needs it. Update: \`$(kv UPGRADE_AGENT_BROWSER "$TC_OUT")\`" ;;
  unknown) out "  ⚠ agent-browser version unknown — \`agent-browser --version\` printed none; the browser check needs ≥ $(kv AGENT_BROWSER_MIN "$TC_OUT"). Update: \`$(kv UPGRADE_AGENT_BROWSER "$TC_OUT")\`" ;;
esac
[[ -n "$TC_INCOMPLETE" ]] && out "  ⚠ Toolchain check incomplete: $TC_INCOMPLETE"
out "SLOT=baseline"

# ---- Flow mode (4d item 5) — needed by the profile line ---------------------------------------------
FLOW_MODE="?"; FLOW_WARNS=(); FLOW_ERR=""
if FL_HELPER="$(resolve scripts/flow-state.sh)"; then
  FL_OUT="$(bash "$FL_HELPER" --project "$PROJECT" --mode 2>&1)"
  m="$(kv MODE "$FL_OUT")"
  if [[ -n "$m" ]]; then FLOW_MODE="$m"; else FLOW_ERR="$(kv ERROR "$FL_OUT")"; [[ -z "$FLOW_ERR" ]] && FLOW_ERR="no MODE= line"; fi
  while IFS= read -r w; do [[ -n "$w" ]] && FLOW_WARNS+=("$w"); done < <(printf '%s\n' "$FL_OUT" | sed -n 's/^WARN=//p')
else FLOW_ERR="scripts/flow-state.sh not found"; fi

# ---- Stack-pack (4), agent models (4b), language (4c), profile (4d items 1–3) -------------------------
PROFILE="$PROJECT/.claude/project/craft-profile.md"
PY_SKIP=""
if [[ -f "$PROFILE" ]]; then
  BLANKED="$(mktemp)"
  # example-regions.sh is the one answer to "is this line an example?" — without it, no answer (CLAUDE.md)
  if ! RG="$(resolve scripts/example-regions.sh)"; then PY_SKIP="scripts/example-regions.sh not found"
  elif ! bash "$RG" blank markdown "$PROFILE" > "$BLANKED" 2>/dev/null; then PY_SKIP="example-regions.sh could not read craft-profile.md"
  fi
fi
AGENTS_DIR="$(resolve agents)" || AGENTS_DIR=""
MODEL_DEFAULTS="$(resolve model-defaults.md)" || MODEL_DEFAULTS=""
PACK_PLUGIN="$(resolve skills)" || PACK_PLUGIN=""

# The python source is read with `read -d ''`, not inside $( … ): bash 3.2 cannot parse a quoted heredoc in a command
# substitution, and this script must still PARSE there — the "bash too old" abort above runs under that bash.
IFS= read -r -d '' PY_SRC <<'PY'
import os, re, sys
project, profile, agents_dir, md_path, pack_root, flow_mode, home = sys.argv[1:8]

def sections(text):
    """{heading: [lines]} for every '## ' heading."""
    out, cur = {}, None
    for line in text.splitlines():
        m = re.match(r'^##\s+(.+?)\s*$', line)
        if m:
            cur = m.group(1); out.setdefault(cur, []); continue
        if cur is not None:
            out[cur].append(line)
    return out

def field(line):
    m = re.match(r'^\s*-\s+\*\*([^*:]+):\*\*\s*(.*?)\s*$', line)
    return (m.group(1).strip(), m.group(2).strip().strip('`')) if m else None

# -- stack-pack ------------------------------------------------------------------------------
print('@stackpack')
try:
    rules = open(os.path.join(project, '.claude/project/rules.md'), encoding='utf-8').read()
except OSError:
    rules = ''
pack = None
for line in sections(rules).get('Personality', []):
    m = re.search(r'Stack-Pack:\**\s*`?([A-Za-z0-9_.-]+)`?', line)
    if m:
        pack = m.group(1); break
if pack and pack != 'none':
    cands = [os.path.join(pack_root, pack, 'SKILL.md')] if pack_root else []
    cands.append(os.path.join(home, '.claude/craft-personalities', pack, 'SKILL.md'))
    if any(os.path.isfile(c) for c in cands):
        print(f'✓ Stack-pack {pack} declared')
    else:
        print(f'⚠ Stack-pack {pack} declared but not found — code-near phases run on the Senior-Developer '
              f'baseline only; add the pack or set Stack-Pack to none')

prof = open(profile, encoding='utf-8').read() if profile != '-' else None
psec = sections(prof) if prof is not None else {}

# -- agent models ----------------------------------------------------------------------------
print('@models')
def declared(md_text, heading, marker):
    lines = sections(md_text).get(heading)
    if not lines:
        return None
    for i, line in enumerate(lines):
        if line.strip().lstrip('>').strip() == marker and i + 1 < len(lines):
            vals = re.findall(r'`([^`]+)`', lines[i + 1])
            return [v for v in vals if not v.startswith('<')] or None
    return None

if not agents_dir or not os.path.isdir(agents_dir):
    print('⚠ Could not locate plugin agents/ directory — model-resolution disabled this session')
else:
    defaults = {}
    for name in sorted(os.listdir(agents_dir)):
        if not name.endswith('.md'):
            continue
        model, fm = 'session', 0
        for line in open(os.path.join(agents_dir, name), encoding='utf-8'):
            if line.strip() == '---':
                fm += 1
                if fm == 2:
                    break
                continue
            m = re.match(r'^model:\s*(\S+)', line)
            if fm == 1 and m:
                model = m.group(1)
        defaults[name[:-3]] = model
    aliases = spawn = None
    if md_path:
        try:
            md = open(md_path, encoding='utf-8').read()
            aliases = declared(md, 'Allowed Model Values', '<!-- craft:model-enum canonical -->')
            spawn = declared(md, 'Spawn-Reachable Values', '<!-- craft:spawn-enum canonical -->')
        except OSError:
            pass
    readable = aliases is not None and spawn is not None
    overrides, unknown, malformed = {}, [], []
    for line in psec.get('Agent Model Overrides', []):
        s = line.strip()
        if not s.startswith('- '):
            continue
        m = re.match(r'^-\s+([A-Za-z0-9_-]+):\s*(\S+)\s*(#.*)?$', s)
        if not m:
            malformed.append(s); continue
        if m.group(1) in defaults:
            overrides[m.group(1)] = m.group(2)
        else:
            unknown.append(m.group(1))
    resolved = {}
    for a, d in defaults.items():
        v = overrides.get(a)
        resolved[a] = v if (v is not None and readable and v in spawn) else d
    line = '✓ Agent models: ' + ', '.join(f'{a}={resolved[a]}' for a in defaults)
    if overrides:
        line += f'  [{len(overrides)} overridden]'
    print(line)
    if readable and any(v not in aliases for v in overrides.values()):
        print('  · Model values are not verified here — an unrecognised override is dropped at the spawn '
              '(see the inert line below), not rejected now.')
    for s in malformed:
        print(f"  ⚠ Override line not parseable: '{s}'")
    for a in unknown:
        print(f"  ⚠ Override for unknown agent '{a}' — typo or removed agent?")
    for a, v in overrides.items():
        if not readable:
            print(f"  ⚠ Could not read model-defaults.md — override reachability unknown; '{a}: {v}' is resolved to "
                  f"the agent's own model, because the spawn resolves the same paths and will drop it (and will say so).")
        elif v not in spawn:
            print(f"  ⚠ Override '{a}: {v}' is inert — it is dropped at spawn time; CRAFT asks for {a}'s own model: "
                  f"{defaults[a]} instead.")
    for a in defaults:
        if resolved[a] == 'fable':
            print(f"  ⚠ {a} runs on fable — may bill usage credits instead of your plan's included limits, and a spawn "
                  f'may stall on a consent prompt (5-minute dialogExpiry, then the turn ends); a headless -p run bills '
                  f'without asking. Never selected automatically.')

# -- language --------------------------------------------------------------------------------
print('@language')
lang = {'Chat': 'system', 'Commits': 'English', 'Comments': 'English'}
for line in psec.get('Operational Language', []):
    f = field(line)
    if f and f[0] in lang and f[1]:
        lang[f[0]] = f[1]
print(f"✓ Language: chat={lang['Chat']}, commits={lang['Commits']}, comments={lang['Comments']}")

# -- profile ---------------------------------------------------------------------------------
print('@profile')
ENUMS = {
    'Execution': {'Mode': ['worktree', 'in-place']},
    'Commit Policy': {'Auto-commit': ['on', 'off'], 'Co-Authored-By': ['on', 'off']},
    'Merge Workflow': {'Type': ['direct', 'pull-request'], 'Protected-main': ['yes', 'no'],
                       'Approval': ['chat', 'github-pr-review'],
                       'Approval-granularity': ['per-slice', 'per-epic', 'auto']},
    'Epic Mode': {'Default': ['parallel', 'sequential']},
    'Permissions': {'Scope': ['minimal', 'standard', 'broad']},
}
OTHER = {'Operational Language', 'Agent Model Overrides', 'Autopilot', 'Slice Flow'}
if prof is None:
    print(f'✓ CRAFT profile: none — plugin defaults (balanced: execution=worktree, commit=on, merge=direct, '
          f'epic=parallel, permissions=standard, flow={flow_mode})')
else:
    eff = {('Execution', 'Mode'): 'worktree', ('Commit Policy', 'Auto-commit'): 'on',
           ('Commit Policy', 'Co-Authored-By'): 'off', ('Merge Workflow', 'Type'): 'direct',
           ('Merge Workflow', 'Protected-main'): 'no', ('Merge Workflow', 'Approval'): 'chat',
           ('Merge Workflow', 'Approval-granularity'): 'auto', ('Epic Mode', 'Default'): 'parallel',
           ('Permissions', 'Scope'): 'standard'}
    warns = []
    m = re.search(r'^>\s*Preset:\s*(\S+)', prof, re.M)
    preset = m.group(1) if m else 'custom'
    for block, lines in psec.items():
        if block in OTHER:
            continue
        if block not in ENUMS:
            warns.append(f"unknown key '{block}' — ignored."); continue
        for line in lines:
            f = field(line)
            if not f:
                continue
            key, val = f
            if key not in ENUMS[block]:
                warns.append(f"unknown key '{block} → {key}' — ignored."); continue
            eff[(block, key)] = val
            if val not in ENUMS[block][key]:
                warns.append(f"'{block} → {key}: {val}' invalid — allowed: {' | '.join(ENUMS[block][key])}.")
    if eff[('Commit Policy', 'Auto-commit')] == 'off' and eff[('Execution', 'Mode')] == 'worktree':
        warns.append('Auto-commit=off requires Execution Mode=in-place (the worktree merge model needs per-sub-task commits).')
    commit = eff[('Commit Policy', 'Auto-commit')] + ('+coauthored-by' if eff[('Commit Policy', 'Co-Authored-By')] == 'on' else '')
    merge = eff[('Merge Workflow', 'Type')]
    if eff[('Merge Workflow', 'Protected-main')] == 'yes':
        merge += '/protected/' + eff[('Merge Workflow', 'Approval')]
    print(f"✓ CRAFT profile: {preset} — execution={eff[('Execution', 'Mode')]}, commit={commit}, merge={merge}, "
          f"epic={eff[('Epic Mode', 'Default')]}, permissions={eff[('Permissions', 'Scope')]}, flow={flow_mode}")
    for w in warns:
        print(f'  ⚠ CRAFT profile: {w}')
PY
if [[ -n "$PY_SKIP" ]]; then PY_OUT=""; PY_RC=0
else PY_OUT="$(python3 -c "$PY_SRC" "$PROJECT" "${BLANKED:--}" "$AGENTS_DIR" "$MODEL_DEFAULTS" "$PACK_PLUGIN" "$FLOW_MODE" "$HOME")"; PY_RC=$?; fi
section() { printf '%s\n' "$PY_OUT" | awk -v s="@$1" '/^@/{p=($0==s); next} p'; }
emit_section() { local l; while IFS= read -r l; do [[ -n "$l" ]] && out "$l"; done < <(section "$1"); }
if [[ -n "$PY_SKIP" ]]; then
  out "⚠ Profile, language and agent-model checks incomplete: $PY_SKIP"
elif [[ "$PY_RC" -ne 0 || -z "$PY_OUT" ]]; then
  out "⚠ Profile, language and agent-model checks incomplete: the python3 step failed (exit $PY_RC)"
else
  emit_section stackpack
  emit_section models
  emit_section language
  emit_section profile
fi
for w in ${FLOW_WARNS[@]+"${FLOW_WARNS[@]}"}; do out "  ⚠ CRAFT profile: $w"; done
[[ -n "$FLOW_ERR" ]] && out "  ⚠ CRAFT profile: Slice Flow check incomplete: $FLOW_ERR"

# ---- Autopilot budget (4d item 4) -------------------------------------------------------------------
if US_HELPER="$(resolve scripts/usage-state.sh)"; then
  US_OUT="$(CLAUDE_PROJECT_DIR="$PROJECT" bash "$US_HELPER" --gate before 2>&1)"
  while IFS= read -r w; do [[ -n "$w" ]] && out "  ⚠ CRAFT profile: $w"; done < <(printf '%s\n' "$US_OUT" | sed -n 's/^WARN=//p')
  lim="$(kv LIMIT_BEFORE "$US_OUT")/$(kv LIMIT_DURING "$US_OUT")/$(kv LIMIT_SEVEN_DAY "$US_OUT")"
  verdict="$(kv VERDICT "$US_OUT")"; mode="$(kv MODE "$US_OUT")"; unk="$(kv UNKNOWN "$US_OUT")"
  case "$mode/$verdict" in
    normal/go)   out "✓ Autopilot budget: $lim — five_hour $(kv FIVE_HOUR "$US_OUT") %, seven_day $(kv SEVEN_DAY "$US_OUT") %" ;;
    normal/stop) out "⚠ Autopilot budget: $lim — an autopilot run would not start a slice now: $(kv REASON "$US_OUT")" ;;
    estimated/stop) out "⚠ Autopilot budget: $lim — no reading in the tap ($unk); on the $(kv ESTIMATE "$US_OUT") an autopilot run would not start a slice now: $(kv REASON "$US_OUT")" ;;
    estimated/go) out "· Autopilot budget: $lim — no reading in the tap ($unk); the $(kv ESTIMATE "$US_OUT"): five_hour ~$(kv FIVE_HOUR "$US_OUT") %, seven_day ~$(kv SEVEN_DAY "$US_OUT") %, judged against $(kv LIMIT_ESTIMATED "$US_OUT") %" ;;
    conservative/*)
      case "$unk" in "no tap at"*) hint="an autopilot run would stop after every slice — step 4h offers to wire the statusline tap" ;;
                     *) hint="the tap is wired — a session's statusline refreshes it" ;; esac
      out "· Autopilot budget: $lim — no usage reading: $unk; $hint" ;;
    *) e="$(kv ERROR "$US_OUT")"; [[ -z "$e" ]] && e="no VERDICT= line"
       out "⚠ Autopilot budget check incomplete: $e" ;;
  esac
else
  out "⚠ Autopilot budget check incomplete: scripts/usage-state.sh not found"
fi

# ---- Read-only context (4e) -------------------------------------------------------------------------
if RO_HELPER="$(resolve scripts/ensure-readonly-context.sh)"; then
  RO_OUT="$(CLAUDE_PROJECT_DIR="$PROJECT" bash "$RO_HELPER" --check 2>&1)"; RO_RC=$?
  declared="$(kv DECLARED "$RO_OUT")"
  if [[ -n "$(kv ERROR "$RO_OUT")" ]]; then out "⚠ Read-only context check incomplete: $(kv ERROR "$RO_OUT")"
  elif [[ "$declared" == 0 ]]; then :
  elif [[ "$RO_RC" == 0 && "$(printf '%s\n' "$RO_OUT" | grep -c '^STATUS=present$')" -ge 1 ]]; then
    out "✓ Read-only context: $declared connected project(s) trusted + research/ (convention)"
  elif [[ "$RO_RC" == 10 ]]; then
    absent="$(printf '%s\n' "$RO_OUT" | grep -c '^ROOT=.* STATUS=absent$')"
    out "⚠ Read-only context: $absent of $declared connected project(s) not yet readable"
    action offer-readonly-apply read-only-context; data offer-readonly-apply HELPER "$RO_HELPER"
  else out "⚠ Read-only context check incomplete: unexpected helper output (exit $RO_RC)"; fi
else
  out "⚠ Read-only context check incomplete: scripts/ensure-readonly-context.sh not found"
fi

# ---- Local-state gitignore (4f) ---------------------------------------------------------------------
if GI_HELPER="$(resolve scripts/ensure-gitignore.sh)"; then
  GI_OUT="$(CLAUDE_PROJECT_DIR="$PROJECT" bash "$GI_HELPER" --check 2>&1)"; GI_RC=$?
  case "$GI_RC/$(kv STATUS "$GI_OUT" | tail -n 1)" in
    0/*) out "✓ Local state gitignored" ;;
    10/*)
      paths="$(printf '%s\n' "$GI_OUT" | sed -n 's/^ENTRY=\(.*\) STATUS=absent$/\1/p' | paste -sd ',' - | sed 's/,/, /g')"
      out "⚠ Local state not gitignored: $paths"
      action offer-gitignore-apply local-state-gitignore
      data offer-gitignore-apply HELPER "$GI_HELPER"; data offer-gitignore-apply PATHS "$paths" ;;
    *) e="$(kv ERROR "$GI_OUT")"; [[ -z "$e" ]] && e="unexpected helper output (exit $GI_RC)"
       out "⚠ Local-state gitignore check incomplete: $e" ;;
  esac
  if [[ "$GI_RC" == 0 || "$GI_RC" == 10 ]]; then
    while IFS= read -r p; do [[ -n "$p" ]] && out "  · $p kept visible — your .gitignore un-ignores it (!rule); left as is"; done \
      < <(printf '%s\n' "$GI_OUT" | sed -n 's/^ENTRY=\(.*\) STATUS=negated$/\1/p')
    while IFS= read -r p; do [[ -n "$p" ]] && out "  ⚠ $p is tracked by git — ignoring does not untrack it; review, then git rm --cached $p"; done \
      < <(printf '%s\n' "$GI_OUT" | sed -n 's/^TRACKED=//p')
  fi
else
  out "⚠ Local-state gitignore check incomplete: scripts/ensure-gitignore.sh not found"
fi

# ---- Delete-safe mode (4g) --------------------------------------------------------------------------
if DM_HELPER="$(resolve scripts/delete-mode.sh)"; then
  DM_OUT="$(bash "$DM_HELPER" --project "$PROJECT" --report 2>&1)"
  case "$(kv MODE "$DM_OUT")" in
    move)
      if [[ -n "$(kv RULE "$DM_OUT")" ]]; then
        out "✓ Delete-safe mode: $(kv RULE_KIND "$DM_OUT") rule $(kv RULE "$DM_OUT") in $(kv RULE_SOURCE "$DM_OUT") — closed plans move to .claude/plans/.closed/"
      else
        reasons="$(printf '%s\n' "$DM_OUT" | sed -n 's/^REASON=//p' | paste -sd ',' - | sed 's/,/, /g')"
        out "✓ Delete-safe mode: settings could not be read ($reasons) — closed plans move to .claude/plans/.closed/"
      fi ;;
    delete) ;;
    *) out "⚠ Delete-safe check incomplete: no MODE= line" ;;
  esac
  if [[ "$(kv HINT "$DM_OUT")" == yes ]]; then
    out "  ⚠ .claude/plans/.closed/ holds $(kv CLOSED_COUNT "$DM_OUT") closed plan(s), the oldest $(kv CLOSED_OLDEST_DAYS "$DM_OUT") day(s) old — empty it when you no longer need them:"
    action print-cleanup-hint delete-safe; data print-cleanup-hint CMD "$(kv HINT_CMD "$DM_OUT")"
  fi
else
  out "⚠ Delete-safe check incomplete: scripts/delete-mode.sh not found"
fi

# ---- Statusline tap (4h) ----------------------------------------------------------------------------
if ST_HELPER="$(resolve scripts/ensure-statusline-tap.sh)"; then
  ST_OUT="$(bash "$ST_HELPER" --project "$PROJECT" --check 2>&1)"
  offer=no
  case "$(kv STATUS "$ST_OUT")" in
    wired)      out "✓ Statusline tap wired" ;;
    absent)     out "· Statusline tap absent: no tap in your statusline — an autopilot run would stop after every slice"; offer=yes ;;
    misrouted)  out "⚠ Statusline tap misrouted: the tap runs from \`$(kv TAP_CURRENT "$ST_OUT")\`, which moves or disappears — the marketplace clone's is the stable one"; offer=yes ;;
    no-refresh) out "⚠ Statusline tap no-refresh: \`refreshInterval\` is missing, the reading goes stale while a run waits on a builder"; offer=yes ;;
    tap-missing) out "· Statusline tap: $(kv REASON "$ST_OUT") — run /craft:upgrade, then /craft:prime" ;;
    overridden)
      by="$(kv OVERRIDDEN_BY "$ST_OUT")"
      if [[ "$(kv OVERRIDE_WIRED "$ST_OUT")" == yes ]]; then out "✓ Statusline tap wired in $by"
      else out "· Statusline tap: $by sets its own statusLine, which wins over your user settings — wire the tap there by hand if you want it"; fi ;;
    unrecognized) out "⚠ Statusline tap: $(kv REASON "$ST_OUT")" ;;
    *) e="$(kv ERROR "$ST_OUT")"; [[ -z "$e" ]] && e="no STATUS= line"
       out "⚠ Statusline tap check incomplete: $e" ;;
  esac
  if [[ "$offer" == yes ]]; then
    settings="$(kv SETTINGS "$ST_OUT")"
    action offer-statusline-apply statusline-tap
    data offer-statusline-apply HELPER "$ST_HELPER"
    data offer-statusline-apply SETTINGS "$settings"
    data offer-statusline-apply SETTINGS_EXISTS "$([[ -f "$settings" ]] && echo yes || echo no)"
    data offer-statusline-apply CURRENT "$(kv CURRENT "$ST_OUT")"
    data offer-statusline-apply PROPOSED "$(kv PROPOSED "$ST_OUT")"
    data offer-statusline-apply REFRESH "$(kv REFRESH "$ST_OUT")"
  fi
else
  out "⚠ Statusline tap check incomplete: scripts/ensure-statusline-tap.sh not found"
fi

# ---- Secret files and dev access (4i) ----------------------------------------------------------------
# Asked only for a section rules.md lacks (F15): a "no" is written as the template's placeholder, so it is not asked
# again; which section counts as there is scripts/secrets-setup.sh's answer, never a version compare.
if SS_HELPER="$(resolve scripts/secrets-setup.sh)"; then
  SS_OUT="$(bash "$SS_HELPER" --project "$PROJECT" --check 2>&1)"; SS_RC=$?
  case "$SS_RC" in
    0)  out "✓ Secret files / dev access: answered in rules.md" ;;
    10) missing="$(printf '%s\n' "$SS_OUT" | sed -n 's/^SECTION=\(.*\) STATUS=absent$/\1/p' | paste -sd ' ' -)"
        names="$(printf '%s\n' "$missing" | tr ' ' '\n' | sed -e 's/^secret-files$/## Secret Files/' -e 's/^dev-access$/## Dev Access/' \
                 | paste -sd ',' - | sed 's/,/, /g')"
        out "· Secret files / dev access not asked yet: rules.md has no $names — the secrets guard runs on its defaults"
        action offer-secrets-setup secrets-setup
        data offer-secrets-setup HELPER "$SS_HELPER"
        data offer-secrets-setup MISSING "$missing" ;;
    *)  e="$(kv ERROR "$SS_OUT")"; [[ -z "$e" ]] && e="exit $SS_RC"
        out "⚠ Secret files / dev access check incomplete: $e" ;;
  esac
else
  out "⚠ Secret files / dev access check incomplete: scripts/secrets-setup.sh not found"
fi

# ---- Active slices (6), stale slices (7), recommended next action (8) ---------------------------------
# Every plan is read through example-regions.sh (blank mode keeps line numbers); an epic plan's entries through
# epic-entry-link.sh resolve, run from the project root as that helper requires.
SL_DIR="$(mktemp -d)"; SL_ERR=""
if ! SL_RG="$(resolve scripts/example-regions.sh)"; then SL_ERR="scripts/example-regions.sh not found"
elif [[ "$has_python" != yes ]]; then SL_ERR="python3 not found"
else
  SL_EL="$(resolve scripts/epic-entry-link.sh)" || SL_EL=""
  for f in "$PROJECT"/.claude/plans/*.md; do
    [[ -f "$f" ]] || continue
    b="$(basename "$f")"
    if ! bash "$SL_RG" blank markdown "$f" > "$SL_DIR/$b" 2>/dev/null; then
      rm -f "$SL_DIR/$b"; : > "$SL_DIR/$b.unreadable"; continue
    fi
    if [[ -n "$SL_EL" ]] && grep -q '^> Epic-ID:' "$SL_DIR/$b"; then
      (cd "$PROJECT" && CLAUDE_PROJECT_DIR="$PROJECT" bash "$SL_EL" resolve ".claude/plans/$b") > "$SL_DIR/$b.resolve" 2>/dev/null
    fi
  done
  RULES="$PROJECT/.claude/project/rules.md"
  [[ -f "$RULES" ]] && bash "$SL_RG" blank markdown "$RULES" > "$SL_DIR/.rules" 2>/dev/null
fi
TODAY="${CRAFT_TEST_TODAY:-$(date +%Y-%m-%d)}"
if [[ -n "$SL_ERR" ]]; then
  out ""; out "⚠ Active-slice scan incomplete: $SL_ERR"
else
  SL_OUT="$(python3 -c "$PY_SLICES" "$PROJECT" "$SL_DIR" "$TODAY" "" 2>/dev/null)"; SL_RC=$?
  if [[ $SL_RC -ne 0 ]]; then out ""; out "⚠ Active-slice scan incomplete: the python3 step failed (exit $SL_RC)"
  else while IFS= read -r line; do out "$line"; done <<<"$SL_OUT"; fi
fi

printf '%s\n' "${BLOCK[@]}"
for a in ${ACTIONS[@]+"${ACTIONS[@]}"}; do printf '%s\n' "$a"; done
exit 0
