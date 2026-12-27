#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# test-ui-paths.sh — the UI-path match and the lock that rests on it (slice-120, D44 → Which slices).
#
# Real git projects against the real packs: what ui-paths-state.sh reads as touched / untouched / released / unknown, and
# what visual-findings-state.sh `land` and `accept` make of it. Then the pins on the call sites, and mutated copies that
# must go red. That every shipped pack carries a readable declaration is test-stack-packs.sh's (C8).

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$SCRIPT_DIR")"
UI="$SCRIPT_DIR/ui-paths-state.sh"; VF="$SCRIPT_DIR/visual-findings-state.sh"
command -v python3 >/dev/null 2>&1 || { echo "FATAL: python3 not found" >&2; exit 2; }
TMP="$(mktemp -d)"; TMP="$(cd "$TMP" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
mkdir -p "$HOME"
PASS=0 FAIL=0
pass() { PASS=$((PASS+1)); echo "  PASS  $1"; }
fail() { FAIL=$((FAIL+1)); echo "  FAIL  $1"; }
P=.claude/plans/slice-901-list.md
E=.claude/plans/epic-900-demo.md

# project <name> <pack|-> [subdir] — a committed git project; prints its root
project() {
  local r="$TMP/$1" d
  d="$r${3:+/$3}"
  mkdir -p "$d/.claude/plans" "$d/.claude/project" "$d/resources/views/mail" "$d/app/Models" "$d/tests"
  { echo "# Rules"; [[ "$2" == - ]] || printf '\n## Personality\n\n- **Stack-Pack:** `%s`\n' "$2"; } > "$d/.claude/project/rules.md"
  echo base > "$d/resources/views/list.blade.php"; echo base > "$d/app/Models/Invoice.php"
  git -C "$r" init -q -b main; git -C "$r" config user.email t@example.invalid; git -C "$r" config user.name t
  plan "$d"; epic "$d"
  git -C "$r" add -A; git -C "$r" commit -qm base
  printf '%s' "$d"
}
# plan <root> [extra Test Strategy line] [status]
plan() {
  printf '# Slice 901 — list\n\n> Status: %s\n> Slice-ID: slice-901\n\n## Test Strategy\n\nrun it\n\n%s\n\n## Verification Evidence\n\n(none yet)\n\n## Recap Draft\n\n(none)\n' \
    "${3:-committing}" "${2:-}" > "$1/$P"
}
# epic <root> [log line]
epic() {
  printf '# Epic 900\n\n> Epic-ID: epic-900\n\n## Slice Decomposition\n\n- [ ] slice-901 — list — the list\n\n## Autopilot Log\n\n- 2026-12-27T10:00:00Z · ▶ · epic-900 · run started\n%s\n' "${2:-}" > "$1/$E"
}
match() { bash "$UI" match --project "$1" --plan "$P" "${@:2}"; }
land() { bash "$VF" land --project "$1" --plan "$P" --phase5 "${2:-command}" --epic "$E"; }
# is <name> <output> <line…> — every line stands in the output
is() {
  local n="$1" o="$2" w; shift 2
  for w in "$@"; do grep -qxF -- "$w" <<< "$o" || { fail "$n — no line '$w' in: $(tr '\n' ' ' <<< "$o" | cut -c1-300)"; return; }; done
  pass "$n"
}
VIEW=resources/views/list.blade.php
REL="- no visible change :: a renamed variable"
LOG="- 2026-12-27T10:00:01Z · ▶ · epic-900 · no visible change released: slice-901 — a renamed variable"

echo "== the match and the lock"
D="$(project touched stack-php-laravel)"
is "a clean tree: untouched" "$(match "$D")" STATE=untouched COUNT=0
echo x >> "$D/app/Models/Invoice.php"
is "a backend diff: untouched" "$(match "$D")" STATE=untouched
is "  → lands" "$(land "$D")" LAND=yes REASON=no_visual_block
echo x >> "$D/$VIEW"
is "a view, no page named: touched" "$(match "$D")" STATE=touched COUNT=1 "FILE=$VIEW"
is "  → held, the file in the reason" "$(land "$D")" LAND=no "REASON=ui_paths_touched:1:$VIEW"
is "  → the human's Phase 5 lands it" "$(land "$D" human)" LAND=yes REASON=phase5_by_human
plan "$D" $'<!-- craft:visual -->\n- page list :: http://127.0.0.1:8000/'
is "a page named: covered" "$(match "$D")" STATE=covered
is "  → the check's verdict decides, as before" "$(land "$D")" LAND=no REASON=verdict:none:no_visual_evidence
plan "$D" $'```\n<!-- craft:visual -->\n- page list :: http://127.0.0.1:8000/\n```'
is "a page named in an example only: touched" "$(match "$D")" STATE=touched

echo "== the way out after the build: the human's [W]"
plan "$D"
is "accept records it on a plan without a block" "$(bash "$VF" accept --project "$D" --plan "$P")" ACCEPT=written
o="$(land "$D")"; [[ "$o" == *LAND=yes*accepted_by_human:* ]] && pass "  → lands" || fail "accepted, but: $o"
python3 - "$D/$P" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
open(p, "w").write(s.replace("(none yet)", "### Run 1 — 2099-01-01T00:00:00Z\n\n- result · pass · 1/1 checks passed", 1))
PY
is "  → held again once newer code was verified" "$(land "$D")" LAND=no "REASON=ui_paths_touched:1:$VIEW"
git -C "$D" checkout -q -- resources; plan "$D"
is "accept writes nothing when no page was touched" "$(bash "$VF" accept --project "$D" --plan "$P")" ACCEPT=none

echo "== the human's release"
echo x >> "$D/$VIEW"; plan "$D" "$REL"; epic "$D" "$LOG"
is "a logged release: released" "$(match "$D" --epic "$E")" STATE=released "RELEASE=a renamed variable"
is "  → lands, the reason recorded" "$(land "$D")" LAND=yes "REASON=no_visible_change:a renamed variable"
epic "$D"
is "a line nobody logged is no release" "$(match "$D" --epic "$E")" STATE=touched REASON=release_line_not_logged
is "  → held, the reason says so" "$(land "$D")" LAND=no "REASON=ui_paths_touched:1:$VIEW:release_line_not_logged"
epic "$D" "$LOG"; plan "$D" "- no visible change :: a renamed variable and more"
is "a reworded line is no release" "$(match "$D" --epic "$E")" STATE=touched REASON=release_line_not_logged
plan "$D" "$REL"; epic "$D" "${LOG/slice-901/slice-902}"
is "another slice's release does not count" "$(match "$D" --epic "$E")" STATE=touched
epic "$D" "${LOG/epic-900/epic-901}"
is "another epic's release does not count" "$(match "$D" --epic "$E")" STATE=touched
epic "$D" $'```\n'"$LOG"$'\n```'
is "a release in an example does not count" "$(match "$D" --epic "$E")" STATE=touched
is "without --epic the line is only reported" "$(match "$D")" STATE=touched "RELEASE=a renamed variable"
epic "$D" "$LOG"; plan "$D" "$REL"$'\n'"- no visible change :: twice"
is "two release lines: doubt" "$(match "$D" --epic "$E")" STATE=unknown REASON=release_line_doubled
plan "$D" "$REL" planning; epic "$D"
is "releases: a plan not yet built, not logged" "$(bash "$UI" releases --project "$D" --epic "$E")" "RELEASE SLICE=slice-901 LOGGED=no REASON=a renamed variable" RELEASE_COUNT=1
epic "$D" "$LOG"
is "releases: logged" "$(bash "$UI" releases --project "$D" --epic "$E")" "RELEASE SLICE=slice-901 LOGGED=yes REASON=a renamed variable"
plan "$D" "$REL" implementing; epic "$D"
is "releases: a line in a plan already building is not offered" "$(bash "$UI" releases --project "$D" --epic "$E")" RELEASE_COUNT=0

echo "== what the slice changed"
D="$(project diff stack-php-laravel)"
echo n > "$D/resources/views/new view.blade.php"
is "an untracked file, with a space" "$(match "$D")" STATE=touched "FILE=resources/views/new view.blade.php"
mkdir -p "$D/resources/css"; echo n > "$D/resources/css/ü.css"
is "a non-ASCII name" "$(match "$D")" COUNT=2 "FILE=resources/css/ü.css"
git -C "$D" add -A; git -C "$D" commit -qm "feat: x" -m "Slice: slice-901"
is "committed under the slice's footer: still counted" "$(match "$D")" STATE=touched COUNT=2
sed 's/slice-901$/slice-90/' "$D/$P" > "$D/x" && mv "$D/x" "$D/$P"
is "another slice's commit does not count" "$(match "$D")" STATE=untouched
D="$(project rename stack-php-laravel)"
git -C "$D" mv $VIEW app/list.php
is "a view moved away: its old name counts" "$(match "$D")" STATE=touched "FILE=$VIEW"
D="$(project mail stack-php-laravel)"; echo x > "$D/resources/views/mail/paid.blade.php"
is "a mail view is no page (not ::)" "$(match "$D")" STATE=untouched
D="$(project ts stack-ts)"; mkdir -p "$D/src/components" "$D/packages/a/test"
echo x > "$D/src/components/Button.test.tsx"; echo x > "$D/packages/a/test/f.html"
is "tests beside the code are no page" "$(match "$D")" STATE=untouched
echo x > "$D/src/components/Button.tsx"
is "the component itself is" "$(match "$D")" STATE=touched COUNT=1 FILE=src/components/Button.tsx
D="$(project api stack-php-api-platform)"; mkdir -p "$D/pwa/app"; echo x > "$D/pwa/Dockerfile"; echo x > "$D/pwa/package.json"
is "a client's Dockerfile and manifest are no page" "$(match "$D")" STATE=untouched
echo x > "$D/pwa/app/page.tsx"; is "its page is" "$(match "$D")" STATE=touched COUNT=1
D="$(project sub stack-php-laravel web)"; echo x >> "$D/$VIEW"
is "a project in a subdirectory" "$(match "$D")" STATE=touched "FILE=$VIEW"
D="$(project sw stack-php-shopware6)"; mkdir -p "$D/custom/plugins/A/src/Resources/views" "$D/src/Resources/views"
echo x > "$D/custom/plugins/A/src/Resources/views/a.html.twig"; echo x > "$D/src/Resources/views/b.html.twig"
is "**/ spans directories" "$(match "$D")" COUNT=2 "FILE=custom/plugins/A/src/Resources/views/a.html.twig"

echo "== no pack, no surface, doubt"
D="$(project nopack -)"; echo x >> "$D/$VIEW"
is "no pack: only the plan counts" "$(match "$D")" STATE=no-pack
is "  → lands" "$(land "$D")" LAND=yes REASON=no_visual_block
D="$(project none none)"; echo x >> "$D/$VIEW"; is "Stack-Pack: none" "$(match "$D")" STATE=no-pack
D="$(project bash stack-bash)"; echo x >> "$D/$VIEW"; is "a stack without pages" "$(match "$D")" STATE=no-surface
D="$(project gone stack-gone)"; echo x >> "$D/$VIEW"
is "a declared pack that is not found: doubt" "$(match "$D")" STATE=unknown REASON=pack_not_found:stack-gone
is "  → held" "$(land "$D")" LAND=no REASON=ui_paths_unknown:pack_not_found:stack-gone
U="$HOME/.claude/craft-personalities/my-pack"; mkdir -p "$U/references"; echo "# x" > "$U/SKILL.md"
D="$(project user my-pack)"; echo x >> "$D/$VIEW"
is "a user's pack without a declaration: only the plan counts" "$(match "$D")" STATE=no-declaration
decl() { { echo "# UI"; echo; printf '%s\n' "$@"; } > "$U/references/ui.md"; }
OK=("<!-- craft:ui -->" "- ui :: resources/**" "- assets :: npm run build" "- seed :: db/" "- layout-test :: none")
decl "${OK[@]}"; is "a user's pack with one" "$(match "$D")" STATE=touched
is "pack prints the values" "$(bash "$UI" pack --project "$D")" DECL=ok "UI=resources/**" "ASSETS=npm run build" SEED=db/ LAYOUT_TEST=none PACK=my-pack
decl "${OK[@]:0:3}"; is "malformed: held" "$(land "$D")" LAND=no REASON=ui_paths_unknown:declaration_malformed:no_seed_line
bad() { is "malformed: $1" "$(bash "$UI" declare "$U")" DECL=malformed "REASON=$2"; }
decl "${OK[@]:1}"; bad "no marker" marker_missing
decl "${OK[@]}" "" "${OK[@]}"; bad "two markers" marker_doubled
decl "${OK[@]}" "- colour :: red"; bad "an unknown line" "line:- colour :: red"
decl "${OK[@]}" "- seed :: x/"; bad "seed twice" seed_doubled
decl "${OK[@]}" "- ui :: none"; bad "none beside a glob" none_beside_a_glob
decl "${OK[@]}" "- not :: ../x/**"; bad "a path outside" "path:../x/**"
decl "${OK[0]}" "- ui :: a/**" "- assets :: none" "- seed :: none" "- layout-test :: dusk"; bad "layout-test without how" layout-test_without_how
{ echo '```'; printf '%s\n' "${OK[@]}"; echo '```'; } > "$U/references/ui.md"; bad "only in an example" marker_missing
decl "${OK[@]}"; sed 's/$/\r/' "$U/references/ui.md" > "$U/x" && mv "$U/x" "$U/references/ui.md"
is "CRLF" "$(bash "$UI" declare "$U")" DECL=ok SEED=db/
mv "$D/../user/.git" "$TMP/git.gone"; o="$(match "$D")"
[[ "$o" == STATE=unknown*REASON=git_unreadable:* ]] && pass "git unreadable: doubt" || fail "git unreadable: $o"

echo "== usage, read-only"
for a in "" "match" "match --project $D" "releases --project $D" "declare /nowhere" "match --project $D --plan"; do
  bash "$UI" $a >/dev/null 2>&1; [[ $? == 2 ]] && pass "usage: '${a%% *}…' exit 2" || fail "usage '$a' is not exit 2"
done
o="$(bash "$UI" match --project "$D" --plan nope.md 2>&1 >/dev/null)"; [[ $? == 3 && "$o" == ERROR=plan_unreadable:* ]] && pass "a missing plan: exit 3" || fail "missing plan: $o"
D="$(project ro stack-php-laravel)"; echo x >> "$D/$VIEW"
sum() { (cd "$D" && find . -type f ! -path './.git/index' -exec cksum {} + | sort); }
a="$(sum)"; match "$D" --epic "$E" >/dev/null; land "$D" >/dev/null; [[ "$a" == "$(sum)" ]] && pass "match and land write nothing" || fail "match or land wrote something"

echo "== the call sites"
# pins <root> — prints one FAIL line per missing site, exit 0 when all stand
pins() {
  python3 - "$1" <<'PY'
import re, sys
root, bad = sys.argv[1], 0
def text(f): return re.sub(r"\s+", " ", open(root + "/" + f, encoding="utf-8").read())
def sec(a):
    s = open(root + "/references/execute.md", encoding="utf-8").read()
    m = re.search(r"<!-- craft:anchor %s -->\n(.*?)(?=\n<!-- craft:anchor |\Z)" % a, s, re.S)
    return re.sub(r"\s+", " ", m.group(1)) if m else ""
def pin(where, hay, *needles):
    global bad
    for n in needles:
        if n not in hay:
            bad += 1; print("FAIL %s: %s" % (where, n))
a1 = sec("a1")
pin("a1", a1, "ui-paths-state.sh\" releases", "before any builder runs", "no visible change released: <slice-id> — <REASON>", "release_line_not_logged")
call = "ui-paths-state.sh\" releases"
if call in a1 and a1.index("run started") > a1.index(call):
    bad += 1; print("FAIL a1: releases before run started")
v = sec("a3-visual")
pin("a3-visual", v, "--epic \"<epic-plan>\"`", "ui_paths_touched", "Never add the block or a release line yourself", "no visible change (released by you)")
pin("output-autopilot", sec("output-autopilot"), "No visible change: <reason>")
t = text("commands/test.md")
pin("test.md", t, "held for touched pages", "ui-paths-state.sh\" match", "Go on without the check", "Name the pages first")
p = text("commands/plan.md")
pin("plan.md", p, "ui-paths-state.sh\" pack", "check assets :: exit=0", "**Never as the only check**", "also when you believe the slice has no page", "never installed", "only the human's `[Y]` releases it")
pin("slice-builder", text("agents/slice-builder.md"), "**Never** write a `- no visible change ::` line")
pin("template", text("templates/slice-plan.md.template"), "- no visible change :: <reason>")
pin("gate forms", text("scripts/visual-findings-state.sh"), r"no visible change \(released by you\)")
sys.exit(1 if bad else 0)
PY
}
if o="$(pins "$REPO")"; then pass "every call site stands"; else fail "call sites:"; echo "$o"; fi

echo "== mutated copies must go red"
copy() { local m; m="$(mktemp -d "$TMP/m.XXXXXX")"; cp -R "$REPO/commands" "$REPO/references" "$REPO/agents" "$REPO/templates" "$REPO/scripts" "$REPO/skills" "$m/"; printf '%s' "$m"; }
M="$(copy)"
red_pin() { # <name> <file> <old> <new>
  cp "$REPO/$2" "$M/$2"
  python3 - "$M/$2" "$3" "$4" <<'PY' || { fail "mutation '$1' could not be built"; return; }
import sys
p, a, b = sys.argv[1:]; s = open(p, encoding="utf-8").read()
if a not in s: sys.exit(1)
open(p, "w", encoding="utf-8").write(s.replace(a, b))
PY
  if pins "$M" >/dev/null; then fail "mutation '$1' stayed green"; else pass "mutation '$1' correctly RED"; fi
  cp "$REPO/$2" "$M/$2"
}
red_pin "a1 logs no release" references/execute.md 'ui-paths-state.sh" releases' 'ui-paths-state.sh" pack'
red_pin "the lock without the epic plan" references/execute.md ' --epic "<epic-plan>"`' '`'
red_pin "the master may add a release" references/execute.md 'Never add the block or a release line yourself' 'Add the block yourself'
red_pin "the test phase shows nothing" commands/test.md 'ui-paths-state.sh" match' 'ui-paths-state.sh" pack'
red_pin "the asset build may stand alone" commands/plan.md '**Never as the only check**' 'Often the only check'
red_pin "the builder may release" agents/slice-builder.md '**Never** write a `- no visible change ::` line' '**Never** forget a `- no visible change ::` line'
D="$(project mut stack-php-laravel)"; echo x >> "$D/$VIEW"
red_run() { # <name> <script> <old> <new> <must not be LAND=no>
  cp "$REPO/scripts/$2" "$M/scripts/$2"
  python3 - "$M/scripts/$2" "$3" "$4" <<'PY' || { fail "mutation '$1' could not be built"; return; }
import sys
p, a, b = sys.argv[1:]; s = open(p, encoding="utf-8").read()
if a not in s: sys.exit(1)
open(p, "w", encoding="utf-8").write(s.replace(a, b))
PY
  if [[ "$(bash "$M/scripts/visual-findings-state.sh" land --project "$D" --plan "$P" --phase5 command --epic "$E")" == LAND=no* ]]; then
    fail "mutation '$1' still holds the slice — the check does not depend on it"; else pass "mutation '$1' correctly RED"; fi
  cp "$REPO/scripts/$2" "$M/scripts/$2"
}
red_run "the lock ignores the match" visual-findings-state.sh 'if state not in ("touched", "unknown"):' 'if True:'
plan "$D" "$REL"
red_run "any release line counts" ui-paths-state.sh 'if rel[0] in logged(sid):' 'if True:'

echo
echo "RESULT: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
