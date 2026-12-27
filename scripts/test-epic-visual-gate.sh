#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# test-epic-visual-gate.sh — the epic check before an autopilot run's merge question (slice-117, D44 → Evidence).
#
# What it covers, end to end:
#   collect   scripts/visual-measure.sh --collect: a landed slice's `<!-- craft:visual -->` block carried into its
#             epic plan's `## Test Strategy` (created above `## UX Demo Script`) — pages united, an equal line once,
#             modes united, the login / server / design line taken once; a page name with another URL or a
#             differing login / server / design line is a `- conflict ::` line (never a guess), which the measure
#             of the epic plan reads as cannot-run; idempotent; CRLF; a fenced decoy; a section without a block;
#             a slice without a block (nothing written); a malformed one; the rest of the epic plan byte-identical.
#   gate      scripts/visual-findings-state.sh gate against real git fixtures: no block → open; a passing check or
#             the human's acceptance newer than the epic branch's last commit outside `.claude/plans/` → open; a
#             later code commit → closed (check_older_than_branch); a commit touching only `.claude/plans/` does not
#             count; fail / cannot-run / no round → closed; a demo block without its `- Visual check:` line (or an
#             unknown phrase) → closed; an acceptance a later code commit aged → closed (accepted_older_than_branch);
#             an unknown branch → closed; read-only; usage.
#   pins      references/execute.md a3 (step 2 runs `a3-visual`, the demo block's `- Visual check:` line),
#             `a3-visual` (land, then collect, the four phrases), `a4-epic-check` (gate first, measure, the server,
#             the ui-checker, append, gate again, the stop with the human's accept command), a5 (the gate before the
#             digest), commands/execute.md's section map, agents/ui-checker.md (The epic check) — mutated copies go red.
# The digest's visual lines are test-epic-digest.sh's.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$SCRIPT_DIR")"
MEASURE="$SCRIPT_DIR/visual-measure.sh"
FINDINGS="$SCRIPT_DIR/visual-findings-state.sh"
for h in "$MEASURE" "$FINDINGS"; do
  [[ -f "$h" ]] || { echo "FATAL: $h not found next to this harness" >&2; exit 2; }
done

PASS=0
FAIL=0
ok()  { printf '  PASS  %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL  %s\n' "$1"; FAIL=$((FAIL + 1)); }
field() { sed -n "s/^$2=//p" <<< "$1" | head -n 1; }

ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_CEILING_DIRECTORIES="$ROOT"

EPIC_REL=".claude/plans/epic-900-demo.md"

# epic_fixture → a project with an epic plan (no Test Strategy yet) and two slice plans
epic_fixture() {
  local d
  d="$(mktemp -d "$ROOT/ep.XXXXXX")"
  mkdir -p "$d/.claude/plans"
  printf '# Epic 900 — demo\n\n> Status: planning\n> Epic-ID: epic-900\n> Epic-Slug: demo\n\n## Vision\n\nv\n\n## UX Demo Script\n\n(no slices landed yet)\n\n## Autopilot Log\n\n- ▶ · epic-900 · run started\n' > "$d/$EPIC_REL"
  slice_plan "$d" 901 '- page list :: http://127.0.0.1:9/list' '- server :: python3 -m http.server 9 :: http://127.0.0.1:9/'
  slice_plan "$d" 902 '- page form :: http://127.0.0.1:9/form' '- page list :: http://127.0.0.1:9/list' '- modes :: light, dark'
  printf '%s' "$d"
}
# slice_plan <dir> <nnn> <block line…> — a slice plan whose Test Strategy holds a block of those lines (none: no block)
slice_plan() {
  local d="$1" n="$2"; shift 2
  {
    printf '# Slice %s\n\n> Status: committing\n> Slice-ID: slice-%s\n\n## Test Strategy\n\nx\n' "$n" "$n"
    if [[ $# -gt 0 ]]; then printf '\n<!-- craft:visual -->\n'; printf '%s\n' "$@"; fi
    printf '\n## Sub-Tasks\n\n- [x] a\n'
  } > "$d/.claude/plans/slice-$n-s.md"
}
collect() { bash "$MEASURE" --collect "$EPIC_REL" --project "$1" ".claude/plans/slice-$2-s.md" 2>&1; }
block_of() { # the epic plan's block lines, marker through the last `- ` line
  awk '/^<!-- craft:visual -->$/{f=1;print;next} f&&/^- /{print;next} f{exit}' "$1/$EPIC_REL"
}

echo "== collect (visual-measure.sh --collect)"
F="$(epic_fixture)"; cp "$F/$EPIC_REL" "$ROOT/e.before"
out="$(collect "$F" 901)"
[[ "$(field "$out" COLLECT)" == added && "$(field "$out" PAGES)" == 1 ]] && ok "first slice → COLLECT=added PAGES=1" || bad "collect first (got: $out)"
python3 - "$ROOT/e.before" "$F/$EPIC_REL" <<'PY' && ok "… ## Test Strategy created directly above ## UX Demo Script, every other byte as it was" || bad "collect placement"
import sys
b, a = open(sys.argv[1]).read(), open(sys.argv[2]).read()
sec = ("## Test Strategy\n\n<!-- craft:visual -->\n- page list :: http://127.0.0.1:9/list\n"
       "- server :: python3 -m http.server 9 :: http://127.0.0.1:9/\n\n")
i = b.index("## UX Demo Script")
sys.exit(0 if a == b[:i] + sec + b[i:] else 1)
PY
cp "$F/$EPIC_REL" "$ROOT/e.one"; out="$(collect "$F" 901)"
[[ "$(field "$out" COLLECT)" == unchanged ]] && cmp -s "$ROOT/e.one" "$F/$EPIC_REL" && ok "the same slice again → unchanged, nothing written" || bad "collect idempotent (got: $out)"
out="$(collect "$F" 902)"
want='<!-- craft:visual -->
- page list :: http://127.0.0.1:9/list
- page form :: http://127.0.0.1:9/form
- modes :: light, dark
- server :: python3 -m http.server 9 :: http://127.0.0.1:9/'
[[ "$(field "$out" COLLECT)" == added && "$(field "$out" PAGES)" == 2 && "$(block_of "$F")" == "$want" ]] \
  && ok "a second slice → pages united (an equal page once), modes united, the server kept" || bad "collect union (got: $out / $(block_of "$F"))"
lp="$(bash "$MEASURE" --login --project "$F" "$EPIC_REL")"
[[ "$(field "$lp" LOGIN)" == none ]] && ok "the epic block parses with the one grammar (--login: none)" || bad "epic block parse (got: $lp)"
slice_plan "$F" 903 '- page list :: http://127.0.0.1:9/other' '- server :: npm run dev :: http://127.0.0.1:3000/'
out="$(collect "$F" 903)"
[[ "$(field "$out" COLLECT)" == conflict && "$(grep -c '^CONFLICT=' <<< "$out")" == 2 ]] \
  && grep -qx -- '- conflict :: slice-903: page list is http://127.0.0.1:9/other here, http://127.0.0.1:9/list in the epic' "$F/$EPIC_REL" \
  && grep -qx -- '- page list :: http://127.0.0.1:9/list' "$F/$EPIC_REL" \
  && ok "another URL for a page and another server → COLLECT=conflict, two conflict lines, the epic's lines kept" || bad "collect conflict (got: $out)"
cp "$F/$EPIC_REL" "$ROOT/e.c"; out="$(collect "$F" 903)"
[[ "$(field "$out" COLLECT)" == unchanged ]] && cmp -s "$ROOT/e.c" "$F/$EPIC_REL" && ok "… the same conflict again is written once" || bad "collect conflict twice (got: $out)"
mo="$(bash "$MEASURE" --project "$F" "$EPIC_REL" 2>&1)"
[[ "$(field "$mo" RESULT)" == cannot-run && "$(field "$mo" REASON)" == conflict:slice-903:* ]] \
  && ok "the measure of an epic plan with a conflict → cannot-run, REASON=conflict:…" || bad "measure conflict (got: $mo)"
slice_plan "$F" 904 '- page a :: http://x/' '- login :: restore k1 check-text "Hi"'
slice_plan "$F" 905 '- page b :: http://x/b' '- login :: restore k2 check-text "Hi"' '- design :: https://d/1'
slice_plan "$F" 906 '- page c :: http://x/c' '- design :: https://d/2'
G="$(epic_fixture)"; cp "$F/.claude/plans/slice-90"[456]-s.md "$G/.claude/plans/"
collect "$G" 904 >/dev/null; out="$(collect "$G" 905)"; out2="$(collect "$G" 906)"
grep -qx -- '- login :: restore k1 check-text "Hi"' "$G/$EPIC_REL" && grep -q -- '- conflict :: slice-905: another login line' "$G/$EPIC_REL" \
  && grep -qx -- '- design :: https://d/1' "$G/$EPIC_REL" && grep -q -- '- conflict :: slice-906: another design reference' "$G/$EPIC_REL" \
  && ok "a second login / design line → a conflict each; the first is kept, a new design line taken while none stood" || bad "collect login/design (got: $out / $out2)"
FORM='- login :: form http://localhost/login :: "#e" = "a@b.test" :: "#p" = "s3ed-pw" :: seed seed/u.php :: submit "#go" :: check-text "Hi"'
FORM2='- login :: form http://localhost/signin :: "#e" = "a@b.test" :: "#p" = "s3ed-pw" :: seed seed/u.php :: check-url **/home'
FF="$(epic_fixture)"
slice_plan "$FF" 907 '- page a :: http://localhost/' "$FORM"; slice_plan "$FF" 908 '- page b :: http://localhost/b' "$FORM"; slice_plan "$FF" 909 '- page c :: http://localhost/c' "$FORM2"
collect "$FF" 907 >/dev/null; out="$(collect "$FF" 908)"; out2="$(collect "$FF" 909)"
[[ "$(grep -cxF -- "$FORM" "$FF/$EPIC_REL")" == 1 && "$(field "$out" COLLECT)" != conflict && "$(field "$out2" COLLECT)" == conflict ]] \
  && grep -qxF -- '- conflict :: slice-909: another login line (form http://localhost/signin)' "$FF/$EPIC_REL" \
  && ok "a form login (slice-121) → carried word for word, an equal one once, another one a conflict without its password" || bad "collect form (got: $out / $out2)"
FF="$(epic_fixture)"; slice_plan "$FF" 909 '- page c :: http://localhost/c' "$FORM2"; collect "$FF" 909 >/dev/null
grep -qxF -- "$FORM2" "$FF/$EPIC_REL" && ok "… its check-url form too" || bad "collect form check-url"
M2="$(epic_fixture)"
slice_plan "$M2" 911 '- page a :: http://x/a'; slice_plan "$M2" 912 '- page b :: http://x/b' '- modes :: dark'
collect "$M2" 911 >/dev/null; collect "$M2" 912 >/dev/null
grep -qx -- '- modes :: light, dark' "$M2/$EPIC_REL" \
  && ok "a slice without a modes line, then a dark-only one → '- modes :: light, dark' (light is never dropped — review R1-2)" \
  || bad "collect modes order (got: $(block_of "$M2"))"
slice_plan "$F" 907
cp "$F/$EPIC_REL" "$ROOT/e.n"; out="$(collect "$F" 907)"
[[ "$(field "$out" COLLECT)" == none ]] && cmp -s "$ROOT/e.n" "$F/$EPIC_REL" && ok "a slice without a block → COLLECT=none, nothing written" || bad "collect none (got: $out)"
slice_plan "$F" 908 '- page x :: ftp://x/'
cp "$F/$EPIC_REL" "$ROOT/e.m"; out="$(collect "$F" 908)"
[[ "$(field "$out" COLLECT)" == malformed && "$(field "$out" REASON)" == slice:malformed:* ]] && cmp -s "$ROOT/e.m" "$F/$EPIC_REL" \
  && ok "a malformed slice block → COLLECT=malformed, nothing written" || bad "collect malformed (got: $out)"
H="$(epic_fixture)"
python3 - "$H/$EPIC_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read()
t = t.replace("## UX Demo Script", "## Test Strategy\n\nThe epic's own notes.\n\n```\n<!-- craft:visual -->\n- page decoy :: http://decoy/\n```\n\n## UX Demo Script")
open(p, "w").write(t)
PY
out="$(collect "$H" 901)"
python3 - "$H/$EPIC_REL" <<'PY' && ok "a section without a block (a fenced decoy in it) → the block becomes its last lines, the decoy untouched" || bad "collect into a section (got: $out)"
import sys
t = open(sys.argv[1]).read()
want = ("## Test Strategy\n\nThe epic's own notes.\n\n```\n<!-- craft:visual -->\n- page decoy :: http://decoy/\n```\n\n"
        "<!-- craft:visual -->\n- page list :: http://127.0.0.1:9/list\n- server :: python3 -m http.server 9 :: http://127.0.0.1:9/\n\n"
        "## UX Demo Script")
sys.exit(0 if want in t else 1)
PY
C="$(epic_fixture)"
python3 - "$C/$EPIC_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read().replace("\n", "\r\n"); open(p, "w", newline="").write(t)
PY
collect "$C" 901 >/dev/null; collect "$C" 902 >/dev/null
python3 - "$C/$EPIC_REL" <<'PY' && ok "CRLF epic plan → the block in CRLF, no bare LF" || bad "collect CRLF"
import re, sys
t = open(sys.argv[1], newline="").read()
sys.exit(0 if "- page form :: http://127.0.0.1:9/form\r\n" in t and not re.search(r"(?<!\r)\n", t) else 1)
PY
R="$(epic_fixture)"; chmod a-w "$R/$EPIC_REL"; out="$(collect "$R" 901)"; rc=$?; chmod u+w "$R/$EPIC_REL"
[[ $rc -eq 3 && -z "$(field "$out" COLLECT)" ]] && ok "an epic plan not writable → exit 3, no COLLECT=" || bad "collect unwritable (rc=$rc, got: $out)"
out="$(bash "$MEASURE" --collect --project "$R" 2>&1)"; rc=$?
[[ $rc -eq 2 ]] && ok "--collect without its epic plan → exit 2" || bad "collect usage (rc=$rc, got: $out)"

echo "== gate (visual-findings-state.sh gate, real git fixtures)"
# git_epic <checks…> → a repo on branch epic-900-demo with one code commit; the epic plan holds a block, two demo
# blocks with their Visual lines and one measure round, then the given checks: P (pass) / H (Heavy) / C (cannot-run) /
# A (the human's acceptance, through the helper). Check times are 2099 (newer than any commit) unless OLD=1.
git_epic() {
  local d
  d="$(mktemp -d "$ROOT/g.XXXXXX")"
  (cd "$d" && git init -q -b main && git config user.email t@t && git config user.name t \
    && echo a > app.txt && git add . && git commit -qm init && git checkout -qb epic-900-demo \
    && echo b >> app.txt && git commit -qam code) >/dev/null 2>&1
  mkdir -p "$d/.claude/plans"
  python3 - "$d/$EPIC_REL" "${OLD:-0}" "$@" <<'PY'
import sys
path, old, specs = sys.argv[1], sys.argv[2] == "1", sys.argv[3:]
year = "2000" if old else "2099"
out = ["# Epic 900 — demo", "", "> Epic-ID: epic-900", "> Epic-Slug: demo", "", "## Test Strategy", "",
       "<!-- craft:visual -->", "- page list :: http://127.0.0.1:9/list", "", "## UX Demo Script", "",
       "### slice-901 — list", "- Trigger: t", "- Phase 5: verified by command", "- Visual check: passed (check 2)", "",
       "### slice-902 — api", "- Visual check: no pages", "", "## Autopilot Log", "", "## Visual Evidence", "",
       "### Run 1 — %s-01-01T00:00:00Z" % year, "", "- list · 768 · light · pass · `x.png`"]
c = 0
for s in specs:
    if s == "A":
        continue
    c += 1
    out += ["", "### Check %d — %s-01-01T00:00:%02dZ · run 1" % (c, year, c), ""]
    out.append({"P": "- note · all good", "H": "- V%d-1 · Heavy · list · 768/light · broken · -" % c,
                "C": "- cannot-run · browser failed"}[s])
open(path, "w").write("\n".join(out) + "\n")
PY
  if [[ " $* " == *" A "* ]]; then bash "$FINDINGS" accept --project "$d" --plan "$EPIC_REL" >/dev/null; fi
  printf '%s' "$d"
}
gate() { bash "$FINDINGS" gate --project "$1" --plan "$EPIC_REL" --branch "${2:-epic-900-demo}" 2>&1; }
gs() { printf '%s/%s' "$(field "$1" GATE)" "$(field "$1" REASON)"; }

F="$(git_epic P)"; out="$(gate "$F")"
[[ "$(gs "$out")" == "open/pass:check_1" && "$(field "$out" COMMIT_AT)" =~ ^20[0-9-]+T[0-9:]+Z$ ]] \
  && ok "a passing check newer than the branch's last commit → open, COMMIT_AT=<UTC>" || bad "gate pass (got: $out)"
grep -q '^SLICE=slice-901 VISUAL=passed (check 2)$' <<< "$out" && grep -q '^SLICE=slice-902 VISUAL=no pages$' <<< "$out" \
  && ok "… one SLICE= line per demo block with its phrase" || bad "gate slice lines (got: $out)"
before="$(cksum < "$F/$EPIC_REL")"; gate "$F" >/dev/null
[[ "$(cksum < "$F/$EPIC_REL")" == "$before" ]] && ok "gate writes nothing" || bad "gate read-only"
F="$(OLD=1 git_epic P)"; out="$(gate "$F")"
[[ "$(field "$out" GATE)" == closed && "$(field "$out" REASON)" == check_older_than_branch:2000-01-01T00:00:01Z\<* ]] \
  && ok "a passing check older than the last commit → closed, check_older_than_branch" || bad "gate older (got: $out)"
F="$(OLD=1 git_epic P)"
(cd "$F" && git add .claude && GIT_COMMITTER_DATE="2098-01-01T00:00:00Z" git commit -qm "plans only") >/dev/null 2>&1
[[ "$(cd "$F" && git log -1 --format=%cI epic-900-demo)" == 2098-01-01* ]] \
  && ok "(premise) the branch's newest commit is a 2098 commit touching only .claude/plans/" || bad "premise: no plans-only commit"
python3 - "$F/$EPIC_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read().replace("2000-01-01T00:00:01Z", "2097-01-01T00:00:01Z")
open(p, "w").write(t)
PY
out="$(gate "$F")"
[[ "$(gs "$out")" == "open/pass:check_1" ]] \
  && ok "a newer commit touching only .claude/plans/ does not age the check" || bad "gate plans-only commit (got: $out)"
F="$(git_epic P H)"; out="$(gate "$F")"
[[ "$(gs "$out")" == "closed/verdict:fail:heavy:1" && "$(field "$out" CHECK)" == 2 ]] && ok "a failing last check → closed, verdict:fail" || bad "gate fail (got: $out)"
F="$(git_epic C)"; out="$(gate "$F")"
[[ "$(gs "$out")" == "closed/verdict:cannot-run:browser failed" ]] && ok "a cannot-run check → closed" || bad "gate cannot-run (got: $out)"
F="$(git_epic)"; out="$(gate "$F")"
[[ "$(gs "$out")" == "closed/verdict:none:no_check_round" ]] && ok "a measure but no check → closed" || bad "gate none (got: $out)"
F="$(git_epic H A)"; out="$(gate "$F")"
[[ "$(field "$out" GATE)" == open && "$(field "$out" REASON)" == accepted_by_human:* ]] \
  && ok "the human's acceptance after a failing check → open, accepted_by_human" || bad "gate accepted (got: $out)"
sleep 1; (cd "$F" && echo c >> app.txt && git commit -qam more) >/dev/null 2>&1; out="$(gate "$F")"
[[ "$(field "$out" GATE)" == closed && "$(field "$out" REASON)" == accepted_older_than_branch:*\<* ]] \
  && ok "… a later code commit → closed again, accepted_older_than_branch" || bad "gate accepted then commit (got: $out)"
F="$(git_epic P)"; sed -i.bak '/^- Visual check: no pages$/d' "$F/$EPIC_REL"; out="$(gate "$F")"
[[ "$(gs "$out")" == "closed/slice_unchecked:slice-902" ]] && ok "a demo block without its Visual line → closed, slice_unchecked" || bad "gate unchecked (got: $out)"
F="$(git_epic P)"; sed -i.bak 's/^- Visual check: no pages$/- Visual check: skipped/' "$F/$EPIC_REL"; out="$(gate "$F")"
[[ "$(gs "$out")" == "closed/slice_unchecked:slice-902" ]] && ok "… an unknown phrase reads the same" || bad "gate bad phrase (got: $out)"
F="$(git_epic P)"; out="$(gate "$F" no-such-branch)"
[[ "$(gs "$out")" == "closed/branch_unreadable:no-such-branch" ]] && ok "an unknown branch → closed, branch_unreadable (doubt)" || bad "gate branch (got: $out)"
F="$(git_epic P)"
python3 - "$F/$EPIC_REL" <<'PY'
import sys, re
p = sys.argv[1]; t = open(p).read()
open(p, "w").write(re.sub(r"## Test Strategy\n\n<!-- craft:visual -->\n- page list :: \S+\n", "## Test Strategy\n\nnone\n", t))
PY
out="$(gate "$F")"
[[ "$(gs "$out")" == "open/no_visual_block" ]] && ok "no block in the epic plan → open, no_visual_block" || bad "gate no block (got: $out)"
F="$(git_epic P)"; out="$(bash "$FINDINGS" gate --project "$F" --plan "$EPIC_REL" 2>&1)"; rc=$?
[[ $rc -eq 2 && -z "$(field "$out" GATE)" ]] && ok "gate without --branch → exit 2, no GATE=" || bad "gate usage (rc=$rc, got: $out)"

F="$(git_epic H)"; bash "$FINDINGS" accept --project "$F" --plan "$EPIC_REL" >/dev/null
grep -qx -- "- note · the epic check's findings accepted by the human; /craft:execute a5 asks on it" "$F/$EPIC_REL" \
  && ! grep -q -- '/craft:execute a3 lands the slice on it' "$F/$EPIC_REL" \
  && ok "accept on an epic plan writes the epic's note, not the slice's (review R1-5)" || bad "accept note on an epic plan"
# every phrase a3-visual writes opens the slice check (review R1-6) — read from the section itself, never copied here
PHRASES="$(python3 - "$REPO/references/execute.md" <<'PY'
import re, sys
t = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r"<!-- craft:anchor a3-visual -->(.*?)<!-- craft:anchor ", t, re.S)
step = re.search(r"\n3\. \*\*The phrase.*", m.group(1), re.S).group(0) if m else ""
print("\n".join(re.findall(r"→\s+`([^`]+)`", step)))
PY
)"
[[ "$(grep -c . <<< "$PHRASES")" == 5 ]] && ok "(premise) a3-visual's step 3 names five phrases" || bad "premise: a3-visual phrases — got: $PHRASES"
while IFS= read -r ph; do
  [[ -n "$ph" ]] || continue
  F="$(git_epic P)"
  PH="$ph" python3 - "$F/$EPIC_REL" <<'PY'
import os, sys
p = sys.argv[1]; t = open(p).read().replace("- Visual check: no pages", "- Visual check: " + os.environ["PH"].replace("<c>", "3"))
open(p, "w").write(t)
PY
  out="$(gate "$F")"
  [[ "$(field "$out" GATE)" == open ]] && ok "a3-visual's phrase '$ph' passes the gate's slice check" || bad "phrase '$ph' → $(gs "$out")"
done <<< "$PHRASES"

echo "== pins: references/execute.md (a3, a3-visual, a4-epic-check, a5), commands/execute.md, agents/ui-checker.md"
EXEC_MD="$REPO/references/execute.md"; ROUTER="$REPO/commands/execute.md"; AGENT="$REPO/agents/ui-checker.md"
pins() { # pins <execute.md> <router> <ui-checker.md> → one line per broken pin
  python3 - "$1" "$2" "$3" <<'PY'
import re, sys
try:
    t, router, agent = (re.sub(r"\s+", " ", open(p, encoding="utf-8").read()) for p in sys.argv[1:4])
except OSError as e:
    print("unreadable: %s" % e)
    sys.exit(0)
def sec(a):
    m = re.search(r"<!-- craft:anchor %s -->(.*?)(?=<!-- craft:anchor |\Z)" % re.escape(a), t)
    return m.group(1) if m else ""
a3, a3v, ec, a5 = sec("a3"), sec("a3-visual"), sec("a4-epic-check"), sec("a5")
broken = []
def need(text, s, why):
    if s not in text:
        broken.append(why)
def order(text, items, why):
    pos = [text.find(s) for s in items]
    if -1 in pos or pos != sorted(pos):
        broken.append(why + " %s" % pos)
need(a3, "2. **The visual lock** — run the section `a3-visual` now, whole", "a3 step 2 runs a3-visual")
need(a3, "- Visual check: <the phrase from 2>", "the demo block carries the Visual line")
order(a3v, ['visual-findings-state.sh" land --project', '`LAND=yes` → `bash "<plugin-root>/scripts/visual-measure.sh" --collect'],
      "a3-visual: the lock, then the collect")
for s, why in (("`no_visual_block` → `no pages`", "phrase no pages"),
               ("`no_visible_change:…` → `no visible change (released by you)`", "phrase no visible change"), ("`pass:check_<c>` → `passed (check <c>)`", "phrase passed"),
               ("`accepted_by_human:…` → `accepted by you ([W])`", "phrase accepted"),
               ("`phase5_by_human` → `Phase 5 by you ([W])`", "phrase Phase 5 by you"),
               ("`malformed`, or no `COLLECT=` line → the slice does not land", "a failed collect does not land")):
    need(a3v, s, "a3-visual: " + why)
order(ec, ["0. **The gate first** — `<f> gate", "`--gate before --epic-plan <epic-plan>`", "Then `<v> --serve stop …`",
           "2. **Measure** — `<v> …`", "3. **The server** — `<v> --serve start …`", "spawn the `ui-checker`",
           "<f> append … --run", "5. **The gate again**", "6. **The stop**"],
      "a4-epic-check order (budget and a leftover server before the measure — review R1-1, R1-3)")
order(ec, ["6. **The stop**", "Run `<v> --serve stop …` first when step 3 started a server", "Release the lock"],
      "the stop ends the server it started")
for s, why in (("`GATE=open` → a5", "an open gate goes on"), ("a re-run never checks over it", "an acceptance is not checked over"),
               ("never a skip, never a pass", "a stop is no pass"), ("`<f> accept --project \"<project-root>\" --plan <epic-plan>`", "the accept command"),
               ("which they run as `! <command>`", "the human runs it"), ("/craft:execute <epic-NNN> --autopilot", "the re-run"),
               ("Release the lock", "the lock released"), ("the `SAVE_CMD=`", "an expired login names the save command"),
               ("keep the right line, drop the conflict line", "a conflict names the block edit"),
               ("no acceptance opens those", "slice_unchecked is no acceptance case"), ("Never a line of your own in `## Visual Evidence`", "rounds only by helper")):
    need(ec, s, "a4-epic-check: " + why)
order(a5, ["**The lock first:** run `a4-epic-check`'s step 0", "epic-digest.sh"], "a5: the gate before the digest")
need(sec("a4"), "through `a4-epic-check` first", "a4 routes to the epic check")
need(sec("a4"), "After the epic's last slice the same stop holds, before `a4-epic-check`", "a4: the budget stop before the epic check")
for a in ("a3-visual", "a4-epic-check"):
    need(router, "- `%s` —" % a, "router map names " + a)
need(agent, "### The epic check", "ui-checker: the epic brief")
need(agent, "the wrapper's `--slice <epic-id>`", "ui-checker: the epic-ID as the wrapper's slice")
print("\n".join(broken))
PY
}
out="$(pins "$EXEC_MD" "$ROUTER" "$AGENT")"
[[ -z "$out" ]] && ok "a3 → a3-visual (lock, collect, phrases) → a4-epic-check (gate, measure, server, checker, gate, stop) → a5 (gate first)" \
  || bad "pins: $out"
MUT="$ROOT/mut"; mkdir -p "$MUT"
mutate() { # mutate <name> <file: exec|router|agent> <old> <new>
  local src
  case "$2" in exec) src="$EXEC_MD" ;; router) src="$ROUTER" ;; agent) src="$AGENT" ;; esac
  python3 - "$src" "$MUT/$1" "$3" "$4" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
if old not in t:
    sys.exit(1)
open(dst, "w", encoding="utf-8").write(t.replace(old, new, 1))
PY
  [[ $? -eq 0 ]] || { bad "mutated ($1): the text to mutate is not in the file — the fixture checks nothing"; return; }
  local e="$EXEC_MD" r="$ROUTER" a="$AGENT"
  case "$2" in exec) e="$MUT/$1" ;; router) r="$MUT/$1" ;; agent) a="$MUT/$1" ;; esac
  [[ -n "$(pins "$e" "$r" "$a")" ]] && ok "mutated ($1) → red" || bad "mutated ($1) stayed green"
}
mutate a5-no-gate exec "**The lock first:** run \`a4-epic-check\`'s step 0" "**The digest first:** skip \`a4-epic-check\`"
mutate check-over-accept exec "a re-run never checks over it" "a re-run checks again"
mutate collect-before-lock exec '`LAND=yes` → `bash "<plugin-root>/scripts/visual-measure.sh" --collect' '`LAND=yes` → nothing more; `--collect` ran before'
mutate stop-is-pass exec "never a skip, never a pass" "a skip is fine"
mutate no-accept-cmd exec '`<f> accept' '`<f> state'
mutate no-visual-line exec "- Visual check: <the phrase from 2>" "- Checked visually: yes"
mutate measure-first exec "2. **Measure** — \`<v> …\`" "0b. **Measure** — \`<v> …\`"
mutate no-budget exec "\`--gate before --epic-plan <epic-plan>\`" "\`--gate never\`"
mutate last-slice-no-stop exec "After the epic's last slice the
same stop holds, before \`a4-epic-check\`" "After the epic's last slice it does not stop: a5 follows"
mutate router-map router "- \`a4-epic-check\` —" "- \`a4-check\` —"
mutate agent-no-epic agent "### The epic check" "### Another check"

echo
echo "RESULT: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
