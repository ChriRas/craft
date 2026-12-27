#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# test-visual-findings-state.sh — self-contained tests for scripts/visual-findings-state.sh, the record of the
# ui-checker's judgement (D44, epic-009 entry `ui-checker`, slice-114), and the pins on its two callers.
#
#   usage / errors      no mode, no --run, a plan / checker file / ## Visual Evidence / ### Run <r> missing → exit 2 / 3,
#                       no VERDICT=, nothing written
#   verdict             Light only → pass; Heavy → fail; a malformed line → fail (doubt), written as `- malformed`;
#                       a cannot-run line → cannot-run; an empty file → cannot-run
#   answered            every measured `fail` of the run needs a finding at that place or a dismissal; one left
#                       unanswered → fail, UNANSWERED= names it
#   screenshot          an existing file under .craft/visual/ or `-`; a missing one or one elsewhere → malformed
#   record              heading `### Check <c> — <UTC> · run <r>`, IDs V<c>-<n> numbered by the helper, appended at the
#                       end of ## Visual Evidence (another section after it, or none), the rest of the plan
#                       byte-identical, earlier rounds byte-identical, CRLF kept, text neutralised, no temp file left
#   state               none without a section or a round; the last round's verdict derived again — a hand-edited
#                       verdict line changes nothing, a damaged finding line is malformed; a round in a fence is an example
#   loop                (slice-116) the failing rounds since the last pass, CAP=3, TRIP=cap / returning (a Heavy finding
#                       at the same <page>@<where> as in the round before; Light never), a cannot-run round neither
#                       counts nor resets, fences, CRLF, a malformed round counts (doubt), read-only
#   land                (slice-116) a3's lock: no block / Phase 5 by the human → yes; block + fail / cannot-run / none /
#                       stale → no; a full verification round after the passing check → no (a subset round does not
#                       count); a fenced marker is no block; no --phase5 → exit 2
#   pins               commands/test.md 5a and agents/ui-checker.md (added with their sub-tasks)
#   login / policy      (slice-115) the wrapper's three action policies, the login read from the slice plan (one plan,
#                       a marker), restoreStatus loaded passes, any other status → exit 5 with SESSION= / SAVE_CMD=,
#                       the page's output held back
#
# Run it directly:   bash scripts/test-visual-findings-state.sh
# It writes nothing outside its own mktemp directory (removed on exit).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$SCRIPT_DIR")"
HELPER="$SCRIPT_DIR/visual-findings-state.sh"
[[ -f "$HELPER" ]] || { echo "FATAL: scripts/visual-findings-state.sh not found next to this harness" >&2; exit 2; }

PASS=0
FAIL=0
ok()  { printf '  PASS  %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL  %s\n' "$1"; FAIL=$((FAIL + 1)); }
has() { grep -qF -- "$2" <<< "$1"; }
field() { sed -n "s/^$2=//p" <<< "$1" | head -n 1; }

ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_CEILING_DIRECTORIES="$ROOT"

PLAN_REL=".claude/plans/slice-900-fixture.md"
SHOT=".craft/visual/slice-900/run-1/list-768-light.png"

# new_fixture → a project with a plan whose ## Visual Evidence holds measure round 1 (list fails at 768/light)
# and a section after it. Variants: new_fixture last (Visual Evidence ends the plan), new_fixture none (no section).
new_fixture() {
  local d kind="${1:-}"
  d="$(mktemp -d "$ROOT/fx.XXXXXX")"
  mkdir -p "$d/.claude/plans" "$d/.craft/visual/slice-900/run-1"
  printf 'png' > "$d/$SHOT"
  {
    printf '# Slice 900 — fixture\n\n> Status: testing\n> Slice-ID: slice-900\n\n## Test Strategy\n\nx\n\n'
    printf '## Verification Evidence\n\n(none yet)\n\n'
    if [[ "$kind" != none ]]; then
      printf '## Visual Evidence\n\n### Run 1 — 2026-12-18T09:00:00Z\n\n'
      printf -- '- list · 768 · light · fail · page 900 px > viewport 768 px · `%s`\n' "$SHOT"
      printf -- '- list · 1024 · light · pass · `x.png`\n- result · fail · 1 of 2 measurements with findings\n'
    fi
    [[ "$kind" == last ]] || printf '\n## Recap Draft\n\n(not yet recorded)\n'
  } > "$d/$PLAN_REL"
  printf '%s' "$d"
}
checker() { printf '%s\n' "$2" > "$1/checker.md"; }
append() { bash "$HELPER" append --project "$1" --plan "$PLAN_REL" --run "${2:-1}" --from "$1/checker.md" 2>&1; }
state() { bash "$HELPER" state --project "$1" --plan "$PLAN_REL" 2>&1; }
plan_text() { cat "$1/$PLAN_REL"; }
DIS="- dismissed · list · 768/light · the table scrolls inside its card on purpose"

echo "== usage / errors"
F="$(new_fixture)"
bash "$HELPER" >/dev/null 2>&1; [[ $? -eq 2 ]] && ok "no mode → exit 2" || bad "no mode exit"
bash "$HELPER" append --project "$F" --plan "$PLAN_REL" --from x >/dev/null 2>&1; [[ $? -eq 2 ]] && ok "append without --run → exit 2" || bad "no run exit"
checker "$F" "$DIS"
bash "$HELPER" append --project "$F" --plan .claude/plans/nope.md --run 1 --from "$F/checker.md" >/dev/null 2>&1
[[ $? -eq 3 ]] && ok "plan not found → exit 3" || bad "plan not found exit"
before="$(plan_text "$F")"
out="$(bash "$HELPER" append --project "$F" --plan "$PLAN_REL" --run 1 --from "$F/none.md" 2>&1)"; rc=$?
[[ $rc -eq 3 && -z "$(field "$out" VERDICT)" ]] && ok "checker file unreadable → exit 3, no VERDICT=" || bad "unreadable checker (rc=$rc: $out)"
out="$(append "$F" 2)"; rc=$?
[[ $rc -eq 3 ]] && has "$out" "run_not_found:2" && [[ "$(plan_text "$F")" == "$before" ]] \
  && ok "run 2 not in ## Visual Evidence → exit 3, plan unchanged" || bad "run not found (rc=$rc: $out)"
F="$(new_fixture none)"; checker "$F" "$DIS"
out="$(append "$F")"; rc=$?
[[ $rc -eq 3 ]] && has "$out" "no_visual_evidence_section" && ok "no ## Visual Evidence → exit 3" || bad "no section (rc=$rc: $out)"

echo "== verdict"
F="$(new_fixture)"
checker "$F" "$(printf '%s\n- finding · Light · list · 1280/light · the heading wraps under the logo · -\n- note · matches the design in principle' "$DIS")"
out="$(append "$F")"
[[ "$(field "$out" VERDICT)" == pass && "$(field "$out" LIGHT)" == 1 && "$(field "$out" DISMISSED)" == 1 && "$(field "$out" CHECK)" == 1 ]] \
  && ok "Light only, the measured fail dismissed → pass, LIGHT=1, DISMISSED=1, CHECK=1" || bad "light pass (got: $out)"
has "$out" "FINDING=V1-1 · Light · list · 1280/light · the heading wraps under the logo · -" \
  && ok "FINDING= carries the numbered line" || bad "FINDING line (got: $out)"
F="$(new_fixture)"
checker "$F" "- finding · Heavy · list · 768/light · the totals column is cut off, the sum cannot be read · $SHOT"
out="$(append "$F")"
[[ "$(field "$out" VERDICT)" == fail && "$(field "$out" HEAVY)" == 1 && "$(field "$out" REASON)" == "heavy:1" && "$(field "$out" UNANSWERED)" == "-" ]] \
  && ok "Heavy at the measured place → fail, REASON=heavy:1, nothing unanswered" || bad "heavy (got: $out)"
F="$(new_fixture)"
checker "$F" "$(printf '%s\n- finding · Medium · list · 768/light · x · -' "$DIS")"
out="$(append "$F")"
[[ "$(field "$out" VERDICT)" == fail && "$(field "$out" MALFORMED)" == 1 ]] && has "$(plan_text "$F")" "- malformed · - finding · Medium" \
  && ok "an unknown severity → malformed, fail, written as \`- malformed\`" || bad "malformed (got: $out)"
F="$(new_fixture)"
checker "$F" "$(printf '%s\nlooks fine to me' "$DIS")"
out="$(append "$F")"
[[ "$(field "$out" VERDICT)" == fail && "$(field "$out" REASON)" == "malformed:1" ]] && ok "free prose → malformed, never a pass" || bad "prose (got: $out)"
F="$(new_fixture)"
checker "$F" "- cannot-run · the block names a login (ui-checker-login)"
out="$(append "$F")"
[[ "$(field "$out" VERDICT)" == cannot-run && "$(field "$out" REASON)" == "the block names a login (ui-checker-login)" ]] \
  && ok "a cannot-run line → cannot-run with its reason" || bad "cannot-run (got: $out)"
F="$(new_fixture)"; checker "$F" ""
out="$(append "$F")"
[[ "$(field "$out" VERDICT)" == cannot-run && "$(field "$out" REASON)" == empty_check ]] && ok "an empty checker file → cannot-run (empty_check)" || bad "empty (got: $out)"

echo "== answered"
F="$(new_fixture)"; checker "$F" "- note · all three steps show the Expected effect"
out="$(append "$F")"
[[ "$(field "$out" VERDICT)" == fail && "$(field "$out" UNANSWERED)" == "list@768/light" ]] && has "$(plan_text "$F")" "- unanswered · list@768/light" \
  && ok "a measured fail passed over in silence → fail, UNANSWERED=list@768/light" || bad "unanswered (got: $out)"
F="$(new_fixture)"; checker "$F" "- finding · Light · list · 768/light · the table needs a horizontal scroll · $SHOT"
out="$(append "$F")"
[[ "$(field "$out" VERDICT)" == pass ]] && ok "a Light finding at the measured place answers it → pass" || bad "answered by finding (got: $out)"
F="$(new_fixture)"; checker "$F" "- dismissed · list · 1024/light · nothing measured there"
out="$(append "$F")"
[[ "$(field "$out" UNANSWERED)" == "list@768/light" ]] && ok "a dismissal at another place does not answer it" || bad "wrong place (got: $out)"

echo "== screenshot"
F="$(new_fixture)"; checker "$F" "$(printf '%s\n- finding · Light · list · step 2 · the dialog covers the button · .craft/visual/slice-900/run-1/step-2.png' "$DIS")"
out="$(append "$F")"
[[ "$(field "$out" MALFORMED)" == 1 ]] && ok "a screenshot that does not exist → malformed" || bad "missing shot (got: $out)"
F="$(new_fixture)"; printf 'x' > "$F/README.md"; checker "$F" "$(printf '%s\n- finding · Light · list · step 1 · x · README.md' "$DIS")"
out="$(append "$F")"
[[ "$(field "$out" MALFORMED)" == 1 ]] && ok "a screenshot outside .craft/visual/ → malformed" || bad "shot elsewhere (got: $out)"
F="$(new_fixture)"; checker "$F" "$(printf '%s\n- finding · Light · list · step 1 · x · .craft/visual/../../README.md' "$DIS")"; printf 'x' > "$F/README.md"
out="$(append "$F")"
[[ "$(field "$out" MALFORMED)" == 1 ]] && ok "a screenshot path climbing out with .. → malformed" || bad "dotdot shot (got: $out)"

echo "== record"
F="$(new_fixture)"; before="$(plan_text "$F")"
checker "$F" "$(printf '%s\n- finding · Light · list · step 1 · a `code` span <!-- and a comment --> · -' "$DIS")"
out="$(append "$F")"
after="$(plan_text "$F")"
head_re='^### Check 1 — [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z · run 1$'
grep -Eq "$head_re" <<< "$after" && ok "heading ### Check 1 — <UTC> · run 1" || bad "heading (plan: $after)"
[[ "${after%%### Check 1*}" == "${before%%## Recap Draft*}" ]] && ok "everything before the round byte-identical (Run 1 included)" || bad "prefix changed"
[[ "${after#*## Recap Draft}" == "${before#*## Recap Draft}" ]] && ok "the section after it byte-identical" || bad "suffix changed"
python3 - "$F/$PLAN_REL" <<'PY' && ok "the round sits directly before ## Recap Draft" || bad "placement"
import sys, re
t = open(sys.argv[1]).read()
assert re.search(r"- verdict · pass · 1 Light, 1 dismissed\n\n## Recap Draft", t), t
PY
has "$after" "a 'code' span <! -- and a comment -- >" && ! has "$after" '`code`' && ok "backticks and comment markers neutralised" || bad "neutral (plan: $after)"
left="$(find "$F/.claude/plans" -name '*.tmp')"
[[ -z "$left" ]] && ok "no temp file left in the plans directory" || bad "a temp file was left: $left"
checker "$F" "- finding · Heavy · list · 768/light · cut off · $SHOT"
mid="$(plan_text "$F")"
out="$(append "$F")"
[[ "$(field "$out" CHECK)" == 2 ]] && has "$out" "FINDING=V2-1 · Heavy" && ok "a second round → Check 2, IDs V2-<n>" || bad "second round (got: $out)"
[[ "$(plan_text "$F")" == "${mid%%## Recap Draft*}"* ]] && ok "round 1 stays byte-identical" || bad "round 1 changed"
F="$(new_fixture last)"; checker "$F" "$DIS"
out="$(append "$F")"
[[ "$(field "$out" VERDICT)" == pass ]] && [[ "$(tail -n 1 "$F/$PLAN_REL")" == "- verdict · pass · 0 Light, 1 dismissed" ]] \
  && ok "## Visual Evidence at the end of the plan → the round ends the plan" || bad "last section (got: $out)"
F="$(new_fixture)"; python3 -c 'import sys;p=sys.argv[1];t=open(p).read();open(p,"w",newline="").write(t.replace("\n","\r\n"))' "$F/$PLAN_REL"
checker "$F" "$DIS"
out="$(append "$F")"
python3 - "$F/$PLAN_REL" <<'PY' && ok "a CRLF plan stays CRLF throughout" || bad "crlf"
import sys
b = open(sys.argv[1], "rb").read()
assert b"### Check 1" in b and b.count(b"\n") == b.count(b"\r\n"), b
PY

echo "== state"
F="$(new_fixture none)"; out="$(state "$F")"
[[ "$(field "$out" VERDICT)" == none && "$(field "$out" REASON)" == no_visual_evidence ]] && ok "no section → none" || bad "state none section (got: $out)"
F="$(new_fixture)"; out="$(state "$F")"
[[ "$(field "$out" VERDICT)" == none && "$(field "$out" REASON)" == no_check_round ]] && ok "a measure round only → none" || bad "state none round (got: $out)"
checker "$F" "- finding · Heavy · list · 768/light · cut off · $SHOT"; append "$F" >/dev/null
out="$(state "$F")"
[[ "$(field "$out" VERDICT)" == fail && "$(field "$out" HEAVY)" == 1 && "$(field "$out" RUN)" == 1 ]] && has "$out" "FINDING=V1-1 · Heavy" \
  && ok "state reads the round append wrote (fail, HEAVY=1, RUN=1)" || bad "state round (got: $out)"
sed -i.bak 's/^- verdict · fail.*/- verdict · pass · all good/' "$F/$PLAN_REL"
out="$(state "$F")"
[[ "$(field "$out" VERDICT)" == fail ]] && ok "a hand-edited verdict line changes nothing" || bad "edited verdict (got: $out)"
sed -i.bak 's/^- V1-1 · Heavy · list/- V1-1 · Heavy · List!/' "$F/$PLAN_REL"
out="$(state "$F")"
[[ "$(field "$out" MALFORMED)" == 1 && "$(field "$out" VERDICT)" == fail ]] && ok "a damaged finding line → malformed on read" || bad "damaged (got: $out)"
F="$(new_fixture)"; checker "$F" "$DIS"; append "$F" >/dev/null
out="$(state "$F")"
[[ "$(field "$out" VERDICT)" == pass && "$(field "$out" UNANSWERED)" == "-" ]] && ok "state: the dismissal still answers the measured fail" || bad "state dismissed (got: $out)"
# A later measure round no check followed (a measure that could not run, a checker that wrote nothing) makes the
# last check stale: it speaks for an earlier page state (review R1-5).
python3 - "$F/$PLAN_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read()
t = t.replace("\n## Recap Draft", "\n### Run 2 — 2026-12-18T10:00:00Z\n\n- result · cannot-run · server_not_ready\n\n## Recap Draft")
open(p, "w").write(t)
PY
out="$(state "$F")"
[[ "$(field "$out" VERDICT)" == none && "$(field "$out" REASON)" == "stale_check:1<2" && "$(field "$out" LATEST_RUN)" == 2 \
   && "$(field "$out" CHECK)" == 1 && -z "$(field "$out" FINDING)" ]] \
  && ok "a check older than the last run → none, REASON=stale_check:1<2 (never the old pass)" || bad "stale check (got: $out)"
checker "$F" "- finding · Light · list · 1280/light · spacing tight · -"; append "$F" 2 >/dev/null
out="$(state "$F")"
[[ "$(field "$out" VERDICT)" == pass && "$(field "$out" RUN)" == 2 && "$(field "$out" LATEST_RUN)" == 2 ]] \
  && ok "… a check of the last run is read again (RUN=2, LATEST_RUN=2)" || bad "check of run 2 (got: $out)"
F="$(new_fixture)"
python3 - "$F/$PLAN_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read()
t = t.replace("\n## Recap Draft", "\n```\n### Check 7 — 2026-12-18T09:00:00Z · run 1\n\n- V7-1 · Heavy · list · 768/light · x · -\n```\n\n## Recap Draft")
open(p, "w").write(t)
PY
out="$(state "$F")"
[[ "$(field "$out" VERDICT)" == none ]] && ok "a round inside a fence is an example → none" || bad "fenced state (got: $out)"
checker "$F" "$DIS"; out="$(append "$F")"
[[ "$(field "$out" CHECK)" == 1 ]] && ok "… and append does not count it (Check 1)" || bad "fenced count (got: $out)"

echo "== loop (slice-116: the autopilot's check → finding → fix → check rounds, derived)"
# rounds_fixture <spec…> → a project whose plan holds one clean measure round and one check per spec, each judging
# that run: P = a pass, H:<page>@<where> = one Heavy finding, L:<page>@<where> = one Light finding, C = cannot-run.
# Several findings in one check: join them with `+` (H:list@768/light+H:form@step 2).
rounds_fixture() {
  local d
  d="$(mktemp -d "$ROOT/lp.XXXXXX")"
  mkdir -p "$d/.claude/plans"
  python3 - "$d/$PLAN_REL" "$@" <<'PY'
import sys
path, specs = sys.argv[1], sys.argv[2:]
out = ["# Slice 900 — fixture", "", "> Status: testing", "> Slice-ID: slice-900", "", "## Test Strategy", "",
       "<!-- craft:visual -->", "- page list :: http://127.0.0.1:1/", "", "## Verification Evidence", "",
       "### Run 1 — 2026-12-18T08:00:00Z · review rounds: 0", "", "- result · pass · 1/1 checks passed", "",
       "## Visual Evidence", "", "### Run 1 — 2026-12-18T09:00:00Z", "",
       "- list · 768 · light · pass · `x.png`", "- result · pass · 0 of 1 measurements with findings"]
for c, spec in enumerate(specs, 1):
    out += ["", "### Check %d — 2026-12-18T09:%02d:00Z · run 1" % (c, c), ""]
    n = 0
    for part in spec.split("+"):
        if part == "P":
            out.append("- note · all good")
        elif part == "C":
            out.append("- cannot-run · browser failed")
        else:
            sev, place = part.split(":", 1)
            page, where = place.split("@", 1)
            n += 1
            out.append("- V%d-%d · %s · %s · %s · defect · -" % (c, n, {"H": "Heavy", "L": "Light"}[sev], page, where))
out += ["", "## Recap Draft", "", "(not yet recorded)", ""]
open(path, "w").write("\n".join(out))
PY
  printf '%s' "$d"
}
loop() { bash "$HELPER" loop --project "$1" --plan "$PLAN_REL" 2>&1; }
land() { bash "$HELPER" land --project "$1" --plan "$PLAN_REL" --phase5 "${2:-command}" 2>&1; }
lk() { printf '%s/%s/%s' "$(field "$1" ROUNDS)" "$(field "$1" TRIP)" "$(field "$1" LAST)"; }
HA="H:list@768/light"; HB="H:list@1280/dark"; HS="H:form@step 2"

F="$(new_fixture none)"; out="$(loop "$F")"
[[ "$(lk "$out")" == "0/-/none" && "$(field "$out" CAP)" == 3 && "$(field "$out" CHECKS)" == "-" ]] \
  && ok "no section → 0 rounds, no trip, CAP=3" || bad "loop no section (got: $out)"
F="$(rounds_fixture P)"; out="$(loop "$F")"
[[ "$(lk "$out")" == "0/-/pass" ]] && ok "one pass → 0 rounds" || bad "loop pass (got: $out)"
F="$(rounds_fixture "$HA")"; out="$(loop "$F")"
[[ "$(lk "$out")" == "1/-/fail" && "$(field "$out" CHECKS)" == 1 ]] && ok "one fail → 1 round, no trip" || bad "loop 1 fail (got: $out)"
F="$(rounds_fixture "$HA" "$HB")"; out="$(loop "$F")"
[[ "$(lk "$out")" == "2/-/fail" && "$(field "$out" RETURNING)" == "-" ]] \
  && ok "two fails at other places → 2 rounds, no trip" || bad "loop 2 fails (got: $out)"
F="$(rounds_fixture "$HA" "$HB" "$HS")"; out="$(loop "$F")"
[[ "$(lk "$out")" == "3/cap/fail" && "$(field "$out" CHECKS)" == "1,2,3" ]] \
  && ok "three fails → TRIP=cap (CHECKS=1,2,3)" || bad "loop cap (got: $out)"
F="$(rounds_fixture "$HA" "$HB" P "$HS")"; out="$(loop "$F")"
[[ "$(lk "$out")" == "1/-/fail" && "$(field "$out" CHECKS)" == 4 ]] && ok "a pass between fails resets the count" || bad "loop reset (got: $out)"
F="$(rounds_fixture "$HA" "$HA")"; out="$(loop "$F")"
[[ "$(lk "$out")" == "2/returning/fail" && "$(field "$out" RETURNING)" == "list@768/light" ]] \
  && ok "a Heavy finding back at the same place → TRIP=returning before the cap" || bad "loop returning (got: $out)"
F="$(rounds_fixture "$HS" "$HB+$HS")"; out="$(loop "$F")"
[[ "$(field "$out" TRIP)" == returning && "$(field "$out" RETURNING)" == "form@step 2" ]] \
  && ok "… a Try-this step place returns too" || bad "loop returning step (got: $out)"
F="$(rounds_fixture "$HB" "$HA" "$HA")"; out="$(loop "$F")"
[[ "$(field "$out" TRIP)" == cap && "$(field "$out" ROUNDS)" == 3 ]] && ok "… the cap wins when both hold (3 rounds)" || bad "loop cap over returning (got: $out)"
F="$(rounds_fixture "$HA+L:list@1024/light" "$HB+L:list@1024/light")"; out="$(loop "$F")"
[[ "$(lk "$out")" == "2/-/fail" ]] && ok "a returning Light finding never trips" || bad "loop light (got: $out)"
F="$(rounds_fixture "$HA" "H:other@768/light")"; out="$(loop "$F")"
[[ "$(field "$out" TRIP)" == "-" ]] && ok "the same width on another page is another place" || bad "loop other page (got: $out)"
F="$(rounds_fixture "$HA" C "$HA")"; out="$(loop "$F")"
[[ "$(lk "$out")" == "2/returning/fail" ]] && ok "a cannot-run round neither counts nor resets" || bad "loop cannot-run between (got: $out)"
F="$(rounds_fixture "$HA" C)"; out="$(loop "$F")"
[[ "$(lk "$out")" == "0/-/cannot-run" ]] && ok "a last cannot-run → LAST=cannot-run, no trip (it stops on its own)" || bad "loop last cannot-run (got: $out)"
F="$(rounds_fixture "$HA" "$HB" "$HS")"
python3 - "$F/$PLAN_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read()
t = t.replace("### Check 3 — ", "```\n### Check 3 — ").replace("\n## Recap Draft", "```\n\n## Recap Draft")
open(p, "w").write(t)
PY
out="$(loop "$F")"
[[ "$(lk "$out")" == "2/-/fail" ]] && ok "a round inside a fence is an example → not counted" || bad "loop fenced (got: $out)"
F="$(rounds_fixture "$HA" "$HB" "$HS")"
python3 - "$F/$PLAN_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read().replace("\n", "\r\n")
open(p, "w", newline="").write(t)
PY
out="$(loop "$F")"
[[ "$(lk "$out")" == "3/cap/fail" ]] && ok "CRLF plan → the same rounds" || bad "loop CRLF (got: $out)"
F="$(rounds_fixture "$HA" P)"
sed -i.bak 's/^- note · all good$/- something else entirely/' "$F/$PLAN_REL"
out="$(loop "$F")"
[[ "$(lk "$out")" == "2/-/fail" ]] && ok "a damaged pass round reads malformed → a fail that counts (doubt)" || bad "loop malformed (got: $out)"
before="$(cksum < "$F/$PLAN_REL")"; loop "$F" >/dev/null; land "$F" >/dev/null
[[ "$(cksum < "$F/$PLAN_REL")" == "$before" ]] && ok "loop and land write nothing" || bad "loop/land read-only"

echo "== land (slice-116: a3's lock — no slice with a UI lands without its passed check)"
F="$(new_fixture)"; out="$(land "$F")"
[[ "$(field "$out" LAND)" == yes && "$(field "$out" REASON)" == no_visual_block ]] && ok "no visual block → LAND=yes" || bad "land no block (got: $out)"
F="$(rounds_fixture P)"; out="$(land "$F")"
[[ "$(field "$out" LAND)" == yes && "$(field "$out" REASON)" == pass:check_1 ]] && ok "block + a passing check → yes" || bad "land pass (got: $out)"
F="$(rounds_fixture "$HA")"; out="$(land "$F")"
[[ "$(field "$out" LAND)" == no && "$(field "$out" REASON)" == "verdict:fail:heavy:1" ]] && ok "block + fail → no, REASON=verdict:fail:heavy:1" || bad "land fail (got: $out)"
F="$(rounds_fixture C)"; out="$(land "$F")"
[[ "$(field "$out" LAND)" == no && "$(field "$out" REASON)" == "verdict:cannot-run:browser failed" ]] && ok "block + cannot-run → no" || bad "land cannot-run (got: $out)"
F="$(rounds_fixture)"; out="$(land "$F")"
[[ "$(field "$out" LAND)" == no && "$(field "$out" REASON)" == "verdict:none:no_check_round" ]] && ok "block + no check → no" || bad "land none (got: $out)"
F="$(rounds_fixture P)"
python3 - "$F/$PLAN_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read()
t = t.replace("\n### Check 1", "\n### Run 2 — 2026-12-18T10:00:00Z\n\n- result · cannot-run · server_not_ready\n\n### Check 1")
open(p, "w").write(t)
PY
out="$(land "$F")"
[[ "$(field "$out" LAND)" == no && "$(field "$out" REASON)" == "verdict:none:stale_check:1<2" ]] && ok "block + a stale pass → no" || bad "land stale (got: $out)"
F="$(rounds_fixture "$HA")"; out="$(land "$F" human)"
[[ "$(field "$out" LAND)" == yes && "$(field "$out" REASON)" == phase5_by_human ]] && ok "Phase 5 by the human ([W]) → yes, even after a fail" || bad "land human (got: $out)"
F="$(rounds_fixture P)"
python3 - "$F/$PLAN_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read()
t = t.replace("\n## Visual Evidence", "### Run 2 — 2026-12-18T11:00:00Z · review rounds: 1\n\n- result · pass · 1/1 checks passed\n\n## Visual Evidence")
open(p, "w").write(t)
PY
out="$(land "$F")"
[[ "$(field "$out" LAND)" == no && "$(field "$out" REASON)" == "check_before_verification:2026-12-18T09:01:00Z<2026-12-18T11:00:00Z" ]] \
  && ok "a full verification round after the passing check (a review loop-back) → no" || bad "land loop-back (got: $out)"
sed -i.bak 's/· review rounds: 1$/· review rounds: 1 · only: suite/' "$F/$PLAN_REL"
out="$(land "$F")"
[[ "$(field "$out" LAND)" == yes ]] && ok "… a debug loop's subset round does not count" || bad "land subset round (got: $out)"
F="$(rounds_fixture "$HA")"
python3 - "$F/$PLAN_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read()
t = t.replace("<!-- craft:visual -->\n- page", "```\n<!-- craft:visual -->\n```\n- page")
open(p, "w").write(t)
PY
out="$(land "$F")"
[[ "$(field "$out" LAND)" == yes && "$(field "$out" REASON)" == no_visual_block ]] && ok "a marker inside a fence is an example → no block" || bad "land fenced marker (got: $out)"
F="$(rounds_fixture "$HA")"; out="$(bash "$HELPER" land --project "$F" --plan "$PLAN_REL" 2>&1)"; rc=$?
[[ $rc -eq 2 && -z "$(field "$out" LAND)" ]] && ok "land without --phase5 → exit 2, no LAND=" || bad "land usage (rc=$rc, got: $out)"

echo "== accept (review R1-1: the human's [W] lands a slice its last check did not pass)"
accept() { bash "$HELPER" accept --project "$1" --plan "$PLAN_REL" 2>&1; }
F="$(new_fixture)"; before="$(cksum < "$F/$PLAN_REL")"; out="$(accept "$F")"
[[ "$(field "$out" ACCEPT)" == none && "$(field "$out" REASON)" == no_visual_block && "$(cksum < "$F/$PLAN_REL")" == "$before" ]] \
  && ok "no visual block → ACCEPT=none, the plan untouched" || bad "accept no block (got: $out)"
F="$(rounds_fixture "$HA" "$HA")"; cp "$F/$PLAN_REL" "$ROOT/acc.before"; out="$(accept "$F")"
AT="$(field "$out" AT)"
[[ "$(field "$out" ACCEPT)" == written && "$(field "$out" CHECK)" == 2 && "$AT" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$ ]] \
  && ok "block + two failing checks → ACCEPT=written CHECK=2 AT=<UTC>" || bad "accept write (got: $out)"
python3 - "$ROOT/acc.before" "$F/$PLAN_REL" "$AT" <<'PY' && ok "… the round is the section's last, every other byte as it was" || bad "accept placement"
import sys
before, after, at = open(sys.argv[1]).read(), open(sys.argv[2]).read(), sys.argv[3]
block = ("### Accepted — %s · by you ([W]) · check 2\n\n- note · Phase 5 passed by the human after the last check;"
         " /craft:execute a3 lands the slice on it\n" % at)
i = before.index("\n## Recap Draft")
sys.exit(0 if after == before[:i].rstrip("\n") + "\n\n" + block + "\n" + before[i + 1:] else 1)
PY
out="$(land "$F")"
[[ "$(field "$out" LAND)" == yes && "$(field "$out" REASON)" == "accepted_by_human:$AT" ]] \
  && ok "land after the acceptance → yes, REASON=accepted_by_human:<AT>" || bad "land accepted (got: $out)"
out="$(bash "$HELPER" state --project "$F" --plan "$PLAN_REL" 2>&1)"
[[ "$(field "$out" VERDICT)" == fail && "$(field "$out" CHECK)" == 2 ]] && ok "… state still reads the last check (fail): an acceptance is no pass" || bad "state after accept (got: $out)"
out="$(loop "$F")"
[[ "$(field "$out" ROUNDS)" == 0 && "$(field "$out" TRIP)" == "-" ]] && ok "… loop: the rounds before it are the human's, never counted again" || bad "loop after accept (got: $out)"
printf '\n### Check 3 — 2099-01-01T00:00:00Z · run 1\n\n- V3-1 · Heavy · list · 768/light · defect · -\n' > "$ROOT/c3"
python3 - "$F/$PLAN_REL" "$ROOT/c3" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read(); i = t.index("\n## Recap Draft")
open(p, "w").write(t[:i].rstrip("\n") + "\n" + open(sys.argv[2]).read() + t[i:])
PY
out="$(loop "$F")"
[[ "$(lk "$out")" == "1/-/fail" ]] && ok "a check after the acceptance counts from 1, no returning across it" || bad "loop after accept + check (got: $out)"
out="$(land "$F")"
[[ "$(field "$out" LAND)" == no && "$(field "$out" REASON)" == "verdict:fail:heavy:1" ]] && ok "… and supersedes it: land → no" || bad "land superseded by check (got: $out)"
F="$(rounds_fixture "$HA")"; accept "$F" >/dev/null
python3 - "$F/$PLAN_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read()
t = t.replace("\n## Visual Evidence", "### Run 2 — 2099-01-01T00:00:00Z · review rounds: 1\n\n- result · pass · 1/1 checks passed\n\n## Visual Evidence")
open(p, "w").write(t)
PY
out="$(land "$F")"
[[ "$(field "$out" LAND)" == no ]] && ok "a full verification round newer than the acceptance → no (the code changed since)" || bad "land accept before verify (got: $out)"
F="$(rounds_fixture "$HA")"; accept "$F" >/dev/null
python3 - "$F/$PLAN_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read(); i = t.index("\n## Recap Draft")
open(p, "w").write(t[:i].rstrip("\n") + "\n\n### Run 2 — 2099-01-01T00:00:00Z\n\n- result · cannot-run · server_not_ready\n" + t[i:])
PY
out="$(land "$F")"
[[ "$(field "$out" LAND)" == no ]] && ok "a measure round after the acceptance → no" || bad "land accept before measure (got: $out)"
F="$(rounds_fixture "$HA")"
python3 - "$F/$PLAN_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read(); i = t.index("\n## Recap Draft")
open(p, "w").write(t[:i] + "\n\n```\n### Accepted — 2099-01-01T00:00:00Z · by you ([W]) · check 1\n```\n" + t[i:])
PY
out="$(land "$F")"
[[ "$(field "$out" LAND)" == no ]] && ok "an acceptance inside a fence is an example → no" || bad "land fenced accept (got: $out)"
sed -i.bak 's/^```$//' "$F/$PLAN_REL"; sed -i.bak 's/ · by you (\[W\]) · check 1$/ · by the builder/' "$F/$PLAN_REL"
out="$(land "$F")"
[[ "$(field "$out" LAND)" == no ]] && ok "an acceptance heading of another form → no" || bad "land malformed accept (got: $out)"
F="$(rounds_fixture)"
python3 - "$F/$PLAN_REL" <<'PY'
import sys, re
p = sys.argv[1]; t = open(p).read()
t = re.sub(r"## Visual Evidence\n.*?(?=## Recap Draft)", "", t, flags=re.S)
open(p, "w").write(t)
PY
out="$(accept "$F")"
python3 - "$F/$PLAN_REL" <<'PY' && ok "no ## Visual Evidence yet → created after ## Verification Evidence, CHECK=-" || bad "accept new section (got: $out)"
import sys
t = open(sys.argv[1]).read()
v, e, r = t.find("## Verification Evidence"), t.find("## Visual Evidence\n\n### Accepted — "), t.find("## Recap Draft")
sys.exit(0 if -1 < v < e < r and " · check -\n" in t else 1)
PY
[[ "$(field "$(land "$F")" LAND)" == yes ]] && ok "… and land reads it → yes" || bad "land new-section accept"
F="$(rounds_fixture "$HA")"
python3 - "$F/$PLAN_REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read().replace("\n", "\r\n"); open(p, "w", newline="").write(t)
PY
accept "$F" >/dev/null
python3 - "$F/$PLAN_REL" <<'PY' && ok "CRLF plan → the round in CRLF, no bare LF" || bad "accept CRLF"
import sys, re
t = open(sys.argv[1], newline="").read()
sys.exit(0 if "### Accepted — " in t and not re.search(r"(?<!\r)\n", t) else 1)
PY
[[ "$(field "$(land "$F")" LAND)" == yes ]] && ok "… and land reads it → yes" || bad "land CRLF accept"
F="$(rounds_fixture "$HA")"; chmod a-w "$F/$PLAN_REL"; out="$(accept "$F")"; rc=$?; chmod u+w "$F/$PLAN_REL"
[[ $rc -eq 3 && -z "$(field "$out" ACCEPT)" ]] && ok "a plan not writable → exit 3, no ACCEPT=" || bad "accept unwritable (rc=$rc, got: $out)"

echo "== visual-browser.sh: the checker's one door to agent-browser"
VB="$SCRIPT_DIR/visual-browser.sh"
SB="$ROOT/stub-bin"; mkdir -p "$SB"
cat > "$SB/agent-browser" <<'STUB'
#!/usr/bin/env bash
printf '%s\t%s\n' "$PWD" "$*" >> "${STUB_LOG:?}"
[[ -n "${AGENT_BROWSER_RESTORE:-}${AGENT_BROWSER_PROFILE:-}${AGENT_BROWSER_CDP:-}${AGENT_BROWSER_CONFIG:-}${AGENT_BROWSER_NAMESPACE:-}" ]] && echo leak >> "$STUB_LOG.leak"
[[ "${1:-}" == --config && "$(cat "${2:-/nonexistent}" 2>/dev/null)" == "{}" ]] || echo "${1:-} ${2:-}" >> "$STUB_LOG.config"
[[ "$*" == *"reload"* ]] && exit 3
# with --restore, agent-browser reports the restore on stderr every call (STUB_RESTORE_STATUS, default loaded)
st="${STUB_RESTORE_STATUS:-loaded}"
[[ " $* " == *" --restore "* && "$st" != none ]] && echo "[agent-browser] restore: $st" >&2
[[ " $* " == *" get text "* ]] && echo "PAGE-TEXT"
[[ -n "${STUB_LAUNCHED:-}" && " $* " != *" --json "* ]] && echo "[agent-browser] launched browser" >&2
[[ -n "${STUB_SLOW_LOGIN:-}" && " $* " == *" fill "* ]] && sleep 1
# a form login (slice-121): the session runs from the first call that opens a page until close
case " $* " in
  *" session list "*) printf '{"success":true,"data":{"sessions":[%s]}}\n' "$(cat "$STUB_LOG.sess" 2>/dev/null)" ;;
  *" get url "*) echo '{"success":true,"data":{"url":"http://127.0.0.1:9/login"}}' ;;
  *" --json wait "*" --timeout 3000 "*) echo '{"success":false,"error":"Wait timed out"}'; exit 1 ;;
  *" --json wait "*) [[ -n "${STUB_NO_MARKER:-}" ]] && { echo '{"success":false,"error":"Wait timed out"}'; exit 1; }; echo '{"success":true}' ;;
  *" close "*) rm -f "$STUB_LOG.sess"; echo '{"success":true}' ;;
  *" --json "*) echo '"craft-ui-checker-slice-900"' > "$STUB_LOG.sess"; echo '{"success":true}' ;;
esac
exit 0
STUB
chmod +x "$SB/agent-browser"
vfix() { # a project with measure's evidence directory, an empty HOME and no managed settings
  local d; d="$(new_fixture)"
  mkdir -p "$d/home/.claude" "$d/managed"; printf '*\n' > "$d/.craft/visual/.gitignore"; : > "$d/log"
  printf '%s' "$d"
}
vb() { local f="$1"; shift; env HOME="$f/home" CRAFT_TEST_MANAGED_DIR="$f/managed" STUB_LOG="$f/log" PATH="$SB:$PATH" \
  bash "$VB" --project "$f" --slice slice-900 -- "$@" 2>&1; }
out="$(bash "$VB" --dropped-env)"
has "$out" "AGENT_BROWSER_RESTORE" && has "$out" "AGENT_BROWSER_PROFILE" && ok "--dropped-env lists the session settings" || bad "dropped-env (got: $out)"
F="$(vfix)"
out="$(vb "$F" open http://127.0.0.1:9/list)"; rc=$?
log="$(cat "$F/log")"; evd="$(cd "$F/.craft/visual/slice-900" && pwd -P)"
cfg="$(cd "$F" && pwd -P)/.craft/visual/neutral-config.json"
pol="$(cd "$F" && pwd -P)/.craft/visual/action-policy-checker.json"
[[ $rc -eq 0 && "$log" == "$evd"$'\t'"--config $cfg --action-policy $pol --session craft-ui-checker-slice-900 open http://127.0.0.1:9/list" ]] \
  && ok "open http → runs with the neutral config, the checker policy and its own session, in the evidence directory" || bad "open (rc=$rc log=$log out=$out)"
: > "$F/log"
out="$(vb "$F" screenshot .craft/visual/slice-900/run-1/step-1.png)"; rc=$?
[[ $rc -eq 0 ]] && has "$(cat "$F/log")" "screenshot $(cd "$F" && pwd -P)/.craft/visual/slice-900/run-1/step-1.png" \
  && ok "screenshot into the evidence directory → handed on as an absolute path" || bad "screenshot (rc=$rc log=$(cat "$F/log") out=$out)"
: > "$F/log"
out="$(vb "$F" screenshot @e3 .craft/visual/slice-900/run-1/el.png)"; rc=$?
[[ $rc -eq 0 ]] && has "$(cat "$F/log")" "screenshot @e3 $(cd "$F" && pwd -P)/.craft/visual/slice-900/run-1/el.png" \
  && ok "an element screenshot (selector, then path) → the path, the last positional, handed on absolute" || bad "element screenshot (rc=$rc log=$(cat "$F/log") out=$out)"
for c in "snapshot -i" "click @e3" "fill @e2 Musterfirma" "get text @e1" "set viewport 1280 900" "wait --load networkidle" "close"; do
  : > "$F/log"; read -r -a argv <<< "$c"
  out="$(vb "$F" "${argv[@]}")"; rc=$?
  [[ $rc -eq 0 && -s "$F/log" ]] && ok "let through: $c" || bad "let through: $c (rc=$rc out=$out)"
done
: > "$F/log"; out="$(vb "$F" reload)"; rc=$?
[[ $rc -eq 3 ]] && ok "agent-browser's exit status passes through" || bad "exit passthrough (rc=$rc)"
printf 'X=canary\n' > "$F/.env"; mkdir -p "$F/site" "$ROOT/outside"; printf '<p>x</p>' > "$F/site/a.html"; printf 'x' > "$ROOT/outside/o.html"
while IFS='|' read -r label argstr; do
  : > "$F/log"; read -r -a argv <<< "$argstr"
  out="$(vb "$F" "${argv[@]}")"; rc=$?
  [[ $rc -eq 4 && ! -s "$F/log" ]] && has "$out" "REFUSED=" && ok "refused, nothing ran: $label" || bad "refused: $label (rc=$rc out=$out log=$(cat "$F/log"))"
done <<EOF
cookies|cookies get
storage|storage local
state save|state save x.json
eval|eval document.cookie
requests|requests
har|har start x.har
upload|upload @e1 /etc/hosts
get value|get value @e4
get attr|get attr @e4 value
set credentials|set credentials a b
set headers|set headers {}
connect|connect 9222
open ftp|open ftp://example.org/x
open file outside the project|open file://$ROOT/outside/o.html
open a secret file in the project|open file://$(cd "$F" && pwd -P)/.env
screenshot without a path|screenshot --full
screenshot outside the evidence directory|screenshot /tmp/x.png
screenshot climbing out with ..|screenshot .craft/visual/slice-900/../../../x.png
a global flag (--restore)|open http://127.0.0.1:9/ --restore human
a second session|snapshot --session other
wait --fn (script by another name)|wait --fn window.ok
close --all|close --all
open with a second URL|open http://127.0.0.1:9/ file:///etc/passwd
screenshot with a value-taking flag before the path|screenshot --depth .craft/visual/slice-900/a.png /tmp/evil.png
screenshot with three positionals|screenshot @e1 .craft/visual/slice-900/a.png /tmp/evil.png
screenshot whose last positional leaves the evidence directory|screenshot .craft/visual/slice-900/a.png /tmp/evil.png
EOF
: > "$F/log"; out="$(vb "$F" open "file://$(cd "$F" && pwd -P)/site/a.html")"; rc=$?
[[ $rc -eq 0 && -s "$F/log" ]] && ok "open a file:// page inside the project the guard allows" || bad "file inside (rc=$rc out=$out)"
: > "$F/log"; out="$(AGENT_BROWSER_RESTORE=human AGENT_BROWSER_PROFILE=/x AGENT_BROWSER_CDP=9222 vb "$F" snapshot)"
[[ -s "$F/log" && ! -f "$F/log.leak" ]] && ok "AGENT_BROWSER_RESTORE / PROFILE / CDP never reach agent-browser" || bad "env leak"
: > "$F/log"; printf '{"profile":"/human"}\n' > "$F/.craft/visual/neutral-config.json"
out="$(AGENT_BROWSER_CONFIG="$F/home/human.json" AGENT_BROWSER_NAMESPACE=human vb "$F" snapshot)"
[[ -s "$F/log" && ! -f "$F/log.leak" ]] && ok "AGENT_BROWSER_CONFIG / NAMESPACE never reach agent-browser" || bad "config env leak"
[[ ! -f "$F/log.config" && "$(cat "$F/.craft/visual/neutral-config.json")" == "{}" ]] \
  && ok "every call loads --config {} (R1-1) — written afresh over a planted file" || bad "neutral config ($(cat "$F/log.config" 2>/dev/null))"
out="$(bash "$VB" --neutral-config "$F")"; rc=$?
[[ $rc -eq 0 && "$out" == "$(cd "$F" && pwd -P)/.craft/visual/neutral-config.json" ]] && ok "--neutral-config prints the config's path" || bad "--neutral-config (rc=$rc out=$out)"
H="$(new_fixture)"; out="$(bash "$VB" --neutral-config "$H/nowhere" 2>&1)"; rc=$?
mv "$H/.craft/visual" "$H/.craft/visual-gone"
out2="$(bash "$VB" --neutral-config "$H" 2>&1)"; rc2=$?
[[ $rc -eq 2 && $rc2 -eq 3 ]] && has "$out2" "ERROR=no_visual_dir" && ok "--neutral-config: no root → usage; no .craft/visual/ → ERROR, nothing written" || bad "--neutral-config errors (rc=$rc/$rc2 out=$out2)"
printf '{ "permissions": { "deny": [ "Bash(agent-browser:*)" ] } }\n' > "$F/home/.claude/settings.json"
: > "$F/log"; out="$(vb "$F" open http://127.0.0.1:9/list)"; rc=$?
[[ $rc -eq 4 && ! -s "$F/log" ]] && has "$out" "REFUSED=rule:" && ok "a deny rule on agent-browser holds through the wrapper (D34)" || bad "rule (rc=$rc out=$out)"
printf '{ "permissions": { "ask": [ "Bash(agent-browser open:*)" ] } }\n' > "$F/home/.claude/settings.json"
: > "$F/log"; out="$(vb "$F" open http://127.0.0.1:9/list)"; rc=$?
[[ $rc -eq 4 && ! -s "$F/log" ]] && ok "an ask rule refuses too (no one to ask inside the wrapper)" || bad "ask rule (rc=$rc out=$out)"
G="$(new_fixture)"; mkdir -p "$G/home/.claude" "$G/managed"; : > "$G/log"
out="$(vb "$G" snapshot)"; rc=$?
[[ $rc -eq 4 ]] && has "$out" "no_evidence_dir" && ok "no measured evidence directory → refused" || bad "no evdir (rc=$rc out=$out)"

echo "== visual-browser.sh: the action policies (slice-115)"
for k in measure measure-form checker login demo; do
  out="$(bash "$VB" --action-policy "$F" "$k")"; rc=$?
  pj="$(cat "$out" 2>/dev/null)"
  [[ $rc -eq 0 && "$out" == "$(cd "$F" && pwd -P)/.craft/visual/action-policy-$k.json" ]] \
    && python3 -c 'import json,sys; p=json.loads(sys.argv[1]); sys.exit(0 if p["default"]=="deny" and p["allow"] and "close" in p["allow"] else 1)' "$pj" \
    && ! has "$pj" '"cookies' && ! has "$pj" '"storage' && ! has "$pj" '"state' \
    && ok "--action-policy $k → default deny, an allowlist with close, no cookies / storage / state action" || bad "policy $k (rc=$rc: $pj)"
done
! has "$(cat "$F/.craft/visual/action-policy-measure.json")" '"fill"' && has "$(cat "$F/.craft/visual/action-policy-measure-form.json")" '"fill"' \
  && ok "only a measure with a form login may type (measure-form)" || bad "fill placement"
has "$(cat "$F/.craft/visual/action-policy-measure.json")" '"evaluate"' && ! has "$(cat "$F/.craft/visual/action-policy-checker.json")" '"evaluate"' \
  && ! has "$(cat "$F/.craft/visual/action-policy-login.json")" '"evaluate"' \
  && ok "only the measure's policy holds evaluate (its own fixed script); the checker and the login never run script" || bad "evaluate placement"
nolaunch=""
for k in measure checker login; do has "$(cat "$F/.craft/visual/action-policy-$k.json")" '"launch"' || nolaunch="$nolaunch $k"; done
[[ -z "$nolaunch" ]] && ok "every policy allows launch (a launch option such as --headed makes it an action the policy judges — slice-115 Phase 5)" \
  || bad "policies without launch:$nolaunch"
missing=""
for a in navigate snapshot click fill gettext screenshot viewport emulatemedia getbyrole isvisible waitforurl; do
  has "$(cat "$F/.craft/visual/action-policy-checker.json")" "\"$a\"" || missing="$missing $a"
done
[[ -z "$missing" ]] && ok "the checker policy names the actions of the commands the wrapper lets through (sampled)" \
  || bad "checker policy lacks:$missing (commands the wrapper lets through)"
out="$(bash "$VB" --action-policy "$F" cookies 2>&1)"; rc=$?
[[ $rc -eq 2 ]] && ok "--action-policy with an unknown kind → usage" || bad "policy kind (rc=$rc)"
out="$(bash "$VB" --action-policy "$H" checker 2>&1)"; rc=$?
[[ $rc -eq 3 ]] && has "$out" "ERROR=no_visual_dir" && ok "--action-policy without .craft/visual/ → ERROR, nothing written" || bad "policy no dir (rc=$rc out=$out)"

echo "== visual-browser.sh: the login comes from the slice plan, the session is checked (slice-115)"
L="$(vfix)"
login_plan() { # login_plan <fixture> <login line|-> — the fixture's plan with a visual block
  local f="$1" line="$2"
  { printf '# Slice 900 — fixture\n\n> Slice-ID: slice-900\n\n## Test Strategy\n\n<!-- craft:visual -->\n- page list :: http://127.0.0.1:9/list\n'
    [[ "$line" != - ]] && printf '%s\n' "$line"
    printf '\n## Sub-Tasks\n\n- [x] one\n'; } > "$(ls "$f"/.claude/plans/slice-900-*.md)"
}
login_plan "$L" '- login :: restore myapp-dev check-text "Welcome back"'
: > "$L/log"; out="$(vb "$L" open http://127.0.0.1:9/list)"; rc=$?
has "$(cat "$L/log")" "--session craft-ui-checker-slice-900 --restore myapp-dev --restore-save never --restore-check-text Welcome back open http://127.0.0.1:9/list" \
  && [[ $rc -eq 0 ]] && ok "a block with a login → --restore <key> --restore-save never --restore-check-text on the call" || bad "login flags (rc=$rc log=$(cat "$L/log"))"
: > "$L/log"; out="$(vb "$L" get text @e1)"; rc=$?
[[ $rc -eq 0 ]] && has "$out" "PAGE-TEXT" && ok "restore: loaded → the output passes through" || bad "loaded passthrough (rc=$rc out=$out)"
for case_ in "loaded_but_invalid|SESSION=expired:myapp-dev" "missing|SESSION=missing:myapp-dev" "none|SESSION=not-restored:none" "decrypt_failed|SESSION=not-restored:decrypt_failed"; do
  IFS='|' read -r st want <<< "$case_"
  : > "$L/log"; out="$(STUB_RESTORE_STATUS="$st" vb "$L" get text @e1)"; rc=$?
  [[ $rc -eq 5 ]] && has "$out" "$want" && has "$out" "SAVE_CMD=bash " && has "$out" "visual-login.sh save" && ! has "$out" "PAGE-TEXT" \
    && ok "restore: $st → exit 5, $want, SAVE_CMD=, the page's output held back" || bad "status $st (rc=$rc out=$out)"
done
login_plan "$L" '- login :: restore myapp-dev'
: > "$L/log"; out="$(vb "$L" snapshot)"; rc=$?
[[ $rc -eq 4 && ! -s "$L/log" ]] && has "$out" "REFUSED=login:malformed" && ok "a login line without a marker → refused, nothing ran" || bad "malformed login (rc=$rc out=$out)"
mkdir -p "$L/seed"; echo "demo@example.test / s3ed-pw" > "$L/seed/users.txt"; git -C "$L" init -q; git -C "$L" add seed/users.txt
login_plan "$L" '- login :: form http://127.0.0.1:9/login :: "#email" = "demo@example.test" :: "#password" = "s3ed-pw" :: seed seed/users.txt :: check-text "Sign out"'
: > "$L/log"; out="$(STUB_NO_MARKER=1 vb "$L" get text @e1)"; rc=$?
[[ $rc -eq 5 && ! -f "$L/log.sess" ]] && has "$out" "SESSION=login-failed:marker_not_shown" && ! has "$out" "PAGE-TEXT" && ! has "$out" "SAVE_CMD" && ! has "$out" "s3ed-pw" \
  && ok "form login failed → exit 5, SESSION=login-failed:…, no page, no save command, the session closed" || bad "form failed (rc=$rc out=$out)"
: > "$L/log"; out="$(vb "$L" get text @e1)"; rc=$?; n1="$(grep -c ' fill ' "$L/log")"; out2="$(vb "$L" get text @e2)"
[[ $rc -eq 0 && "$n1" == 2 && "$(grep -c ' fill ' "$L/log")" == 2 ]] && has "$out" "PAGE-TEXT" && has "$out2" "PAGE-TEXT" && ! has "$(cat "$L/log")" "--restore" \
  && ok "form login → typed before the session's first call, never again while it runs" || bad "form once (rc=$rc n1=$n1 out=$out)"
[[ "$(grep -v 'session list' "$L/log" | grep -oE -- '--action-policy [^ ]+ --session [^ ]+' | sort -u | grep -c .)" == 1 ]] \
  && ok "… one policy and session on the login's calls and the checker's" || bad "form flags differ: $(cat "$L/log")"
: > "$L/log"; out="$(STUB_LAUNCHED=1 vb "$L" get text @e1)"; rc=$?
[[ $rc -eq 5 && ! -f "$L/log.sess" ]] && has "$out" "SESSION=login-lost:browser_restarted" && ! has "$out" "PAGE-TEXT" \
  && ok "a browser that restarted under the session → exit 5, SESSION=login-lost, no page, the session closed (R1-2)" || bad "login lost (rc=$rc out=$out)"
: > "$L/log"; STUB_SLOW_LOGIN=1 vb "$L" get text @e1 >"$L/o1" & p1=$!; sleep 1.5; out2="$(vb "$L" get text @e2)"; wait "$p1"
[[ "$(grep -c ' fill ' "$L/log")" == 2 && "$(grep -n ' get text ' "$L/log" | head -n 1 | cut -d: -f1)" -gt "$(grep -n ' fill ' "$L/log" | tail -n 1 | cut -d: -f1)" ]] \
  && has "$out2" "PAGE-TEXT" && ok "a second first call waits for the running login (R1-2)" || bad "parallel first calls: $(cut -f2 "$L/log" | sed 's/.*slice-900 //')"
printf '' > "$L/.craft/visual/slice-900/craft-ui-checker-slice-900.login"; : > "$L/log"; vb "$L" get text @e1 >/dev/null
[[ "$(grep -c ' fill ' "$L/log")" == 2 ]] && grep -q ' close$' "$L/log" && ok "a session whose login was cut off → closed and logged in anew (R1-2)" || bad "cut-off login"
vb "$L" close >/dev/null; : > "$L/log"; vb "$L" close >/dev/null
! has "$(cat "$L/log")" " fill " && ok "close never logs in" || bad "close logged in"
vb "$L" snapshot >/dev/null; [[ "$(grep -c ' fill ' "$L/log")" == 2 ]] && ok "a session closed since → logged in anew" || bad "form after close"
vb "$L" close >/dev/null
login_plan "$L" -
: > "$L/log"; out="$(vb "$L" snapshot)"; rc=$?
[[ $rc -eq 0 ]] && ! has "$(cat "$L/log")" "--restore" && ok "a block without a login → no restore flag" || bad "no login (rc=$rc log=$(cat "$L/log"))"
cp "$(ls "$L"/.claude/plans/slice-900-*.md)" "$L/.claude/plans/slice-900-other.md"
: > "$L/log"; out="$(vb "$L" snapshot)"; rc=$?
[[ $rc -eq 4 && ! -s "$L/log" ]] && has "$out" "REFUSED=slice_plan:2_plans" && ok "two plans for the slice → refused (doubt), nothing ran" || bad "two plans (rc=$rc out=$out)"
M="$(vfix)"; mv "$M/.claude/plans" "$M/.claude/plans-gone"; mkdir -p "$M/.claude/plans"
: > "$M/log"; out="$(vb "$M" snapshot)"; rc=$?
[[ $rc -eq 4 && ! -s "$M/log" ]] && has "$out" "REFUSED=slice_plan:0_plans" && ok "no plan for the slice → refused, nothing ran" || bad "no plan (rc=$rc out=$out)"

echo "== pins: agents/ui-checker.md"
AGENT="$REPO/agents/ui-checker.md"
fm="$(sed -n '2,/^---$/p' "$AGENT")"
has "$fm" "name: ui-checker" && has "$fm" "model: opus" && ok "frontmatter: name ui-checker, model opus" || bad "agent frontmatter"
tools="$(sed -n 's/^tools: //p' <<< "$fm")"
! has "$tools" '"Edit"' && ! has "$tools" '"Task"' && ok "tools: no Edit, no Task (classifies, spawns nothing)" || bad "agent tools: $tools"
# the walk goes through the wrapper only: every command block line that drives a browser names visual-browser.sh
direct="$(grep -nE '^[[:space:]]*(bash +)?agent-browser ' "$AGENT")"
[[ -z "$direct" ]] && grep -qF 'scripts/visual-browser.sh" --project' "$AGENT" \
  && ok "browser calls only through scripts/visual-browser.sh" || bad "a direct agent-browser call: $direct"
grep -qF -- '- cannot-run · the login'"'"'s session is not restored (<the SESSION= value>) — the human saves it again' "$AGENT" \
  && grep -qF 'exits 5 with `SESSION=`' "$AGENT" && ok "an expired session (wrapper exit 5) → cannot-run, the human saves it again" || bad "agent session rule"
if grep -qF 'ui-checker-login' "$AGENT"; then bad "agents/ui-checker.md still stops on every login (names ui-checker-login)"; else ok "no stop on every login line left in the agent"; fi
grep -qF 'never leave a measured `fail` unanswered' "$AGENT" && ok "every measured fail answered (hard constraint)" || bad "agent unanswered rule"
# the checker-file grammar is the helper header's; the agent's copy is bound to it (heads and field count)
heads() { sed -n "$2" "$1" | grep -oE -- '^(#   )?- (finding|dismissed|note|cannot-run) ·' | sed 's/^#   //' | sort -u; }
seps() { sed -n "$2" "$1" | grep -E -- "^(#   )?- $3 ·" | head -n 1 | grep -o ' · ' | wc -l | tr -d ' '; }
H_RANGE='/^# The checker file/,/^# `append` writes/p'
A_RANGE='/^### 6\. Write your checker file/,/^## Return/p'
[[ "$(heads "$HELPER" "$H_RANGE")" == "$(heads "$AGENT" "$A_RANGE")" && -n "$(heads "$AGENT" "$A_RANGE")" ]] \
  && ok "the agent's checker format names the helper header's four line kinds" || bad "checker heads differ: helper=[$(heads "$HELPER" "$H_RANGE" | tr '\n' ' ')] agent=[$(heads "$AGENT" "$A_RANGE" | tr '\n' ' ')]"
for k in finding dismissed; do
  [[ "$(seps "$HELPER" "$H_RANGE" "$k")" == "$(seps "$AGENT" "$A_RANGE" "$k")" ]] \
    && ok "\`$k\` has the same number of fields in both" || bad "$k fields: helper=$(seps "$HELPER" "$H_RANGE" "$k") agent=$(seps "$AGENT" "$A_RANGE" "$k")"
done

echo "== pins: commands/test.md 5a (judged on the joined text: sentences wrap)"
TEST_MD="$REPO/commands/test.md"
t5a="$(sed -n '/^### Sub-step 5a/,/^Derive the demo invocation/p' "$TEST_MD" | tr '\n' ' ' | tr -s ' ')"
pos() { python3 -c 'import sys; t=sys.argv[1]; i=t.find(sys.argv[2]); print(i if i >= 0 else 999999)' "$t5a" "$1"; }
p_measure="$(pos 'scripts/visual-measure.sh" --project')"; p_spawn="$(pos 'subagent_type: "ui-checker"')"
p_append="$(pos 'scripts/visual-findings-state.sh" append')"; p_show="$(pos 'Phase 5a — Visual check')"; p_ask="$(pos 'AskUserQuestion')"
[[ $p_measure -lt $p_spawn && $p_spawn -lt $p_append && $p_append -lt $p_show && $p_show -lt $p_ask && $p_ask -lt 999999 ]] \
  && ok "5a runs measure → ui-checker → append → the Visual check block → the human's choice, in that order, before the demo" \
  || bad "5a order: measure=$p_measure spawn=$p_spawn append=$p_append show=$p_show ask=$p_ask"
has "$t5a" "What a spawn site must do*, for the agent \`ui-checker\`" \
  && ok "5a points the spawn at model-defaults.md → What a spawn site must do (edit 1, in place of the frozen model-enum lists)" || bad "5a spawn pointer"
has "$t5a" "Could not read model-defaults.md — spawning ui-checker without a model" \
  && ok "5a states the unreachable-declaration fallback (B-R7-1)" || bad "5a fallback sentence"
has "$t5a" "Never write the round, the IDs or the verdict yourself" && ok "5a leaves the record to the helper" || bad "5a record rule"
has "$t5a" "In an autopilot run, Subagent Mode step 0b runs steps 1, 3 and 4 below with no human" \
  && ok "5a points the autopilot at Subagent Mode step 0b (slice-116)" || bad "5a pointer to 0b"
has "$t5a" "never a silent skip" && ok "5a: fail / cannot-run go to the human, never a silent skip" || bad "5a no silent skip"
grep -qE '^allowed-tools: .*"Task"' "$TEST_MD" && ok "commands/test.md may spawn (Task in allowed-tools)" || bad "test.md allowed-tools lacks Task"
has "$t5a" '`REASON=` and `SAVE_CMD=`' && has "$t5a" '### ⚠ Your action' && has "$t5a" 'visual-measure.sh --login --project' \
  && has "$t5a" 'never one you compose' && ok "5a: an expired session → the helper's save command as the human's action, never composed" || bad "5a save command"

echo "== pins: commands/test.md Subagent Mode 0b + agents/slice-builder.md (slice-116; joined text, mutated copies go red)"
# pins_0b <test.md> <slice-builder.md> → prints one line per broken pin (nothing when all hold)
pins_0b() {
  python3 - "$1" "$2" <<'PY'
import re, sys
test, builder = (re.sub(r"\s+", " ", open(p, encoding="utf-8").read()) for p in sys.argv[1:3])
m = re.search(r"## Subagent Mode \(when called by `/craft:execute`\)(.*?)(?=## What This Command Does NOT Do)", test)
sm = m.group(1) if m else ""
a0 = sm[sm.find("0a. "):sm.find("0b. ")] if "0a. " in sm and "0b. " in sm else ""
b0 = sm[sm.find("0b. "):sm.find("1. Prepare 5a")] if "0b. " in sm else ""
def at(t, s):
    i = t.find(s)
    return i if i >= 0 else None
broken = []
if "run **0b** (the visual check) first. Only when 0b passes is Phase 5 passed" not in a0:
    broken.append("0a's pass does not route through 0b")
judge_at = at(b0, 'Judge, then record') or 0
stop_after = b0.find('--serve stop --project', judge_at)
first_stop = at(b0, '--serve stop --project')
measure_at = at(b0, "**Measure** (5a step 1)")
if first_stop is None or measure_at is None or first_stop > measure_at:
    broken.append("0b first stops a server an interrupted run left behind, before the measure (review R1-5)")
order = [at(b0, s) for s in ('--serve start --project', 'Judge, then record')] + [stop_after if stop_after >= 0 else None] + [at(b0, s) for s in (
                             'visual-findings-state.sh" loop --project', '<!-- craft:writes status=implementing -->',
                             '<!-- craft:writes status=blocked -->')]
if None in order or order != sorted(order):
    broken.append("0b order (serve start → judge/record → serve stop → loop → implementing → blocked): %s" % order)
for s, why in (("its steps 1, 3 and 4 as written there", "0b delegates to 5a's steps 1, 3 and 4"),
               ("`RESULT=none` → the plan has no visual block: 0b passes", "no block passes"),
               ("never a command of your own", "the server only through --serve"),
               ("never counted by you", "the rounds are the helper's"),
               ("`- [ ] Visual <V-ID> — <page> · <where> · <deviation>`", "a sub-task per Heavy finding"),
               ("`**Visual check <CHECK> → loop-back to Phase 4**", "the loop-back decision line"),
               ("`TRIP=cap` or `TRIP=returning` → the stop below", "a trip stops"),
               ("**`VERDICT=fail` with `HEAVY=0`** — the checker's doubt", "a fail without a Heavy finding stops (review R1-3)"),
               ("never a skip, never a pass", "a stop is no pass"),
               ("`Blocked-status: testing`", "blocked at testing"),
               ("**Write the blocked state** defines it", "the blocked state is the builder's one definition"),
               ("escalation package — at most 15 lines", "the escalation package"),
               ("a `SAVE_CMD=` as printed (the human runs it as `! <command>`), never one you compose", "the save command"),
               ("`awaiting-block-decision` handoff and stop", "the handoff")):
    if s not in b0:
        broken.append("0b: " + why)
wb = test[test.find("#### If `[W]` Works"):test.find("#### If `[B]` Bug")]
if 'visual-findings-state.sh" accept --project' not in wb or "Subagent Mode, whose 0a / 0b write this status too, never runs it" not in wb:
    broken.append("[W] records the acceptance, and only there (review R1-1)")
if " accept " in sm or "accept --project" in sm or "accept --project" in builder:
    broken.append("Subagent Mode or the slice-builder runs accept — an acceptance is the human's (review R1-1)")
if "a `[W]` (recorded there as the acceptance) lands the slice" not in b0:
    broken.append("0b: the stop names the recorded acceptance")
for s, why in (("its step 0b runs the visual check", "the builder runs 0b"),
               ("you do not judge your own page", "the builder does not judge its page"),
               ("go back to step 1, build those sub-tasks, and Phase 5 runs again from 0a", "the loop-back walks again"),
               ("So does the visual check's stop (`commands/test.md` → Subagent Mode step 0b)", "the blocker section names 0b")):
    if s not in builder:
        broken.append("slice-builder: " + why)
print("\n".join(broken))
PY
}
BUILDER_MD="$REPO/agents/slice-builder.md"
out="$(pins_0b "$TEST_MD" "$BUILDER_MD")"
[[ -z "$out" ]] && ok "0b: measure → serve start → judge / record → serve stop → loop → loop-back or blocked stop; the builder runs it" \
  || bad "0b pins: $out"
MUT="$ROOT/mut"; mkdir -p "$MUT"
mutate() { # mutate <name> <python replace: old> <new> — a copy of test.md with one change; its pins must go red
  python3 - "$TEST_MD" "$MUT/$1.md" "$2" "$3" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
assert old in t, old
open(dst, "w", encoding="utf-8").write(t.replace(old, new, 1))
PY
  [[ -n "$(pins_0b "$MUT/$1.md" "$BUILDER_MD")" ]] && ok "mutated test.md ($1) → red" || bad "mutated test.md ($1) stayed green"
}
mutate no-loop 'visual-findings-state.sh" loop --project' 'visual-findings-state.sh" state --project'
mutate stop-first '`bash "<plugin-root>/scripts/visual-measure.sh" --serve start' '`bash "<plugin-root>/scripts/visual-measure.sh" --serve stop'
mutate no-route 'run **0b** (the visual check) first. Only when 0b passes is Phase 5 passed' 'Phase 5 is passed'
mutate no-leftover-stop '**First, a server left behind.** `bash "<plugin-root>/scripts/visual-measure.sh" --serve stop' '**First, a server left behind.** `bash "<plugin-root>/scripts/visual-measure.sh" --serve status'
mutate heavy0-loops '**`VERDICT=fail` with `HEAVY=0`** — the checker' '**`VERDICT=fail`** — the checker'
mutate composed-save 'runs it as `! <command>`), never one you compose' 'runs it as `! <command>`), or one you compose'
mutate no-accept 'visual-findings-state.sh" accept --project' 'visual-findings-state.sh" state --project'
mutate accept-in-0b '`Blocked-status: testing`,' '`Blocked-status: testing` (run `visual-findings-state.sh" accept --project` first),'
mutate pause-not-block '<!-- craft:writes status=blocked --> Set `Status: blocked`' '<!-- craft:writes status=paused --> Set `Status: paused`'
python3 - "$BUILDER_MD" "$MUT/builder.md" <<'PY'
import sys
t = open(sys.argv[1], encoding="utf-8").read()
open(sys.argv[2], "w", encoding="utf-8").write(t.replace("you do not judge your own page", "you judge your own page", 1))
PY
[[ -n "$(pins_0b "$TEST_MD" "$MUT/builder.md")" ]] && ok "mutated slice-builder.md (judges its own page) → red" || bad "mutated slice-builder.md stayed green"

echo "== pins: references/execute.md a3 — the visual lock before /craft:commit (slice-116)"
pins_a3() { # pins_a3 <execute.md> → one line per broken pin
  python3 - "$1" <<'PY'
import re, sys
t = re.sub(r"\s+", " ", open(sys.argv[1], encoding="utf-8").read())
m = re.search(r"<!-- craft:anchor a3 -->(.*?)<!-- craft:anchor a4 -->", t)
a3 = m.group(1) if m else ""
broken = []
# slice-117: the lock lives in its own section `a3-visual`; a3's step 2 runs it, before the demo block and the commit
step2 = a3.find("2. **The visual lock** — run the section `a3-visual` now, whole")
lock, land = a3.find("visual-findings-state.sh\" land --project"), a3.find("Then land it.")
demo = a3.find("**The demo block**")
if step2 < 0 or land < 0 or step2 > land or lock < a3.find("<!-- craft:anchor a3-visual -->"):
    broken.append("the land check runs before /craft:commit")
if demo < 0 or step2 > demo:
    broken.append("the land check runs before the demo block (a slice that does not land writes nothing — review R1-2)")
for s, why in (("--phase5 <command | human> --epic \"<epic-plan>\"` (`human` when a3's step 1 read `[W]`)", "--phase5 from step 1's phrase"),
               ("`LAND=no` → the slice does not land", "LAND=no does not land"),
               ("<!-- craft:writes status=blocked --> set `Status: blocked`", "the blocked state"),
               ("`Blocked-status: testing`", "back to testing on unblock"),
               ("stop the run like a Handoff (a2)", "a stop like a2's"),
               ("`REASON=accepted_by_human:…` (the human passed Phase 5 after a stop, `/craft:test`) → the phrase from a3's step 1 is `Phase 5 by you ([W])`",
                "an accepted slice lands as the human's Phase 5 (review R1-1)")):
    if s not in a3:
        broken.append(why)
print("\n".join(broken))
PY
}
EXEC_MD="$REPO/references/execute.md"
out="$(pins_a3 "$EXEC_MD")"
[[ -z "$out" ]] && ok "a3 runs visual-findings-state.sh land before /craft:commit; LAND=no → blocked at testing, the run stops" || bad "a3 pins: $out"
python3 - "$EXEC_MD" "$MUT/execute.md" <<'PY'
import sys
t = open(sys.argv[1], encoding="utf-8").read()
open(sys.argv[2], "w", encoding="utf-8").write(t.replace("slice does not land:", "slice lands anyway:", 1))
PY
[[ -n "$(pins_a3 "$MUT/execute.md")" ]] && ok "mutated execute.md (LAND=no lands) → red" || bad "mutated execute.md stayed green"
python3 - "$EXEC_MD" "$MUT/execute2.md" <<'PY'
import sys
t = open(sys.argv[1], encoding="utf-8").read()
open(sys.argv[2], "w", encoding="utf-8").write(t.replace("the phrase from a3's step 1 is `Phase 5 by you ([W])`", "the phrase from 1 stands", 1))
PY
[[ -n "$(pins_a3 "$MUT/execute2.md")" ]] && ok "mutated execute.md (accepted slice keeps 'verified by command') → red" || bad "mutated execute.md (accept phrase) stayed green"

echo "== pins: commands/plan.md Subagent Mode + agents/slice-planner.md — the visual block for a page (slice-116)"
pins_plan() { # pins_plan <plan.md> <slice-planner.md> → one line per broken pin
  python3 - "$1" "$2" <<'PY'
import re, sys
plan, planner = (re.sub(r"\s+", " ", open(p, encoding="utf-8").read()) for p in sys.argv[1:3])
m = re.search(r"## Subagent Mode \(when called by `/craft:execute`\)(.*?)(?=## What This Command Does NOT Do)", plan)
sm = m.group(1) if m else ""
broken = []
for s, why in (("**The visual block, for a page** (D44, slice-116)", "the rule in Subagent Mode"),
               ("in doubt it does", "in doubt a page changes"),
               ("`<!-- craft:visual -->` block (grammar: the header of `scripts/visual-measure.sh`)", "the grammar's one home"),
               ("`NEEDS-HUMAN:` line saying so, never a guessed URL", "an unknown page is a question"),
               ("A project without pages (a CLI, a library, a backend) gets no block", "no block without pages")):
    if s not in sm:
        broken.append("plan.md: " + why)
# slice-118 widened the pointer to the visual and demo blocks
if "the visual and demo blocks for an entry that changes a page — are the Subagent Mode's rules; follow them there" not in planner:
    broken.append("slice-planner.md: the pointer to the Subagent Mode's blocks")
print("\n".join(broken))
PY
}
PLAN_MD="$REPO/commands/plan.md"; PLANNER_MD="$REPO/agents/slice-planner.md"
out="$(pins_plan "$PLAN_MD" "$PLANNER_MD")"
[[ -z "$out" ]] && ok "plan.md's Subagent Mode requires the visual block for a page (NEEDS-HUMAN when unknown); the planner points there" \
  || bad "plan pins: $out"
python3 - "$PLAN_MD" "$MUT/plan.md" <<'PY'
import sys
t = open(sys.argv[1], encoding="utf-8").read()
open(sys.argv[2], "w", encoding="utf-8").write(t.replace("never a guessed URL", "or a likely URL", 1))
PY
[[ -n "$(pins_plan "$MUT/plan.md" "$PLANNER_MD")" ]] && ok "mutated plan.md (a guessed URL) → red" || bad "mutated plan.md stayed green"

echo
echo "RESULT: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
