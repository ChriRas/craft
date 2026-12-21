#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# test-demo-steps-state.sh — the demo steps and their data (slice-118, D44 → Test data).
#
# What it covers:
#   parser    scripts/demo-steps-state.sh against fixture plans: no blocks (none), a visual block without a demo block
#             (no_demo_block), every data kind (none / what exists / missing: / seed: with and without its `Seed:`
#             sub-task, a wrapped sub-task), the STEP= line format, every malformed shape (numbering gap, no steps, two
#             markers, another line in the block, empty data, `missing:` without a case, `seed:` without `→ <file>`, a
#             `- step` line outside the block), a fenced decoy, a marker outside ## Test Strategy, CRLF, read-only,
#             usage and an unreadable plan.
#   pins      commands/plan.md (step 3b asks with AskUserQuestion and writes seed: plus its sub-task; P7; the Subagent
#             Mode's demo block, an architect's note never answering `missing:`, P7 only warning), the slice-plan
#             template, agents/slice-planner.md, commands/test.md 5a, agents/ui-checker.md and references/execute.md
#             (a3, the plan gate's `Demo step` line, its footnote and ap-gate) — mutated copies go red.
# DEMO_OPEN in the plan gate is test-plan-gate-state.sh's.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$SCRIPT_DIR")"
HELPER="$SCRIPT_DIR/demo-steps-state.sh"
[[ -f "$HELPER" ]] || { echo "FATAL: scripts/demo-steps-state.sh not found next to this harness" >&2; exit 2; }

PASS=0
FAIL=0
ok()  { printf '  PASS  %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL  %s\n' "$1"; FAIL=$((FAIL + 1)); }
expect() { if [[ "$2" == "$3" ]]; then ok "$1"; else bad "$1 — got '$2', want '$3'"; fi; }
field() { sed -n "s/^$2=//p" <<< "$1" | head -n 1; }
reasons() { sed -n 's/^REASON=//p' <<< "$1" | paste -sd' ' -; }

ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT
REL=".claude/plans/slice-950-demo.md"

# plan <test-strategy body> [sub-tasks body] → a fixture project; prints its directory
plan() {
  local d
  d="$(mktemp -d "$ROOT/p.XXXXXX")"
  mkdir -p "$d/.claude/plans"
  printf '# Slice 950 — demo\n\n> Status: planning\n> Slice-ID: slice-950\n\n## Trigger\n\nt\n\n## Test Strategy\n\n%s\n\n## Sub-Tasks\n\n%s\n\n## Decisions Made During This Slice\n\n- (none yet)\n' \
    "$1" "${2:-- [ ] 1. build it}" > "$d/$REL"
  printf '%s' "$d"
}
run() { (cd "$1" && CLAUDE_PROJECT_DIR="$1" bash "$HELPER" "$REL" 2>&1); }
VIS='<!-- craft:visual -->
- page list :: http://x/list'
SEED_ST='- [ ] 1. build it
- [ ] 2. Seed: a paid invoice with its receipt → database/seeders/DemoSeeder.php'

echo "== parser"
D="$(plan 'x')"; out="$(run "$D")"
expect "no blocks → STATE=none OPEN=0" "$(field "$out" STATE)/$(field "$out" OPEN)" "none/0"
D="$(plan "$VIS")"; out="$(run "$D")"
expect "a visual block without a demo block → open, no_demo_block" "$(field "$out" STATE)/$(field "$out" OPEN)/$(reasons "$out")" "open/1/no_demo_block"
DEMO="$VIS

<!-- craft:demo -->
- step 1 :: open the invoice list :: data none
- step 2 :: open a paid invoice :: data missing: a paid invoice with its receipt
- step 3 :: download the receipt :: data the demo customer ACME in the seed"
D="$(plan "$DEMO")"; out="$(run "$D")"
expect "a missing step → OPEN=1 REASON=missing:step_2 (the plan's assertion)" "$(field "$out" OPEN)/$(reasons "$out")" "1/missing:step_2"
expect "… STATE=open" "$(field "$out" STATE)" "open"
grep -qx 'STEP=2 KIND=missing COVERED=no ACTION=open a paid invoice DATA=missing: a paid invoice with its receipt' <<< "$out" \
  && grep -qx 'STEP=1 KIND=none COVERED=yes ACTION=open the invoice list DATA=none' <<< "$out" \
  && grep -qx 'STEP=3 KIND=exists COVERED=yes ACTION=download the receipt DATA=the demo customer ACME in the seed' <<< "$out" \
  && ok "STEP= lines: n, kind, covered, action and data as written" || bad "STEP lines — got: $out"
SEEDDEMO="$VIS

<!-- craft:demo -->
- step 1 :: open a paid invoice :: data seed: a paid invoice with its receipt → database/seeders/DemoSeeder.php"
D="$(plan "$SEEDDEMO" "$SEED_ST")"; out="$(run "$D")"
expect "seed: with its Seed: sub-task → complete" "$(field "$out" STATE)/$(field "$out" OPEN)" "complete/0"
D="$(plan "$SEEDDEMO" '- [ ] 1. build it
- [x] 2. generate the demo data:
  Seed: a paid invoice with its receipt → database/seeders/DemoSeeder.php')"; out="$(run "$D")"
expect "… a wrapped sub-task carrying it reads as one" "$(field "$out" STATE)" "complete"
D="$(plan "$SEEDDEMO")"; out="$(run "$D")"
expect "seed: without the sub-task → open, seed_without_subtask:step_1" "$(field "$out" STATE)/$(reasons "$out")" "open/seed_without_subtask:step_1"
D="$(plan "$SEEDDEMO" '- [ ] 1. build it

Seed: a paid invoice with its receipt → database/seeders/DemoSeeder.php (a note, no sub-task)')"; out="$(run "$D")"
expect "… a Seed: line that is no sub-task does not cover it" "$(field "$out" STATE)" "open"
D="$(plan '<!-- craft:demo -->
- step 1 :: open the help page :: data none')"; out="$(run "$D")"
expect "a demo block without pages is read too → complete" "$(field "$out" STATE)" "complete"

malformed() { # <label> <test-strategy body> <reason prefix>
  local d o; d="$(plan "$2")"; o="$(run "$d")"
  if [[ "$(field "$o" STATE)" == malformed && "$(reasons "$o")" == *"$3"* && "$(field "$o" OPEN)" -ge 1 ]] && ! grep -q '^STEP=' <<< "$o"; then
    ok "$1 → malformed ($3), counted open, no STEP= line"
  else bad "$1 — got: $o"; fi
}
malformed "a numbering gap" '<!-- craft:demo -->
- step 1 :: a :: data none
- step 3 :: b :: data none' "malformed:numbering_line_"
malformed "the marker without a step" '<!-- craft:demo -->

text' "malformed:no_steps"
malformed "two markers" '<!-- craft:demo -->
- step 1 :: a :: data none

<!-- craft:demo -->
- step 1 :: b :: data none' "malformed:2_markers"
malformed "another line in the block" '<!-- craft:demo -->
- step 1 :: a :: data none
- page list :: http://x/' "malformed:line_"
malformed "empty data" '<!-- craft:demo -->
- step 1 :: a :: data ' "malformed:"
malformed "missing: without a business case" '<!-- craft:demo -->
- step 1 :: a :: data missing:' "malformed:missing_needs_business_case_line_"
malformed "seed: without → <file>" '<!-- craft:demo -->
- step 1 :: a :: data seed: a paid invoice' "malformed:seed_needs_business_case_and_file_line_"
# review R1-3: a kind word in another spelling, or a placeholder, is no data that exists
for slip in "Missing: a paid invoice" "seed a paid invoice → db/S.php" "None"; do
  malformed "the kind word spelled '$slip'" "<!-- craft:demo -->
- step 1 :: a :: data $slip" "malformed:data_kind_spelling_line_"
done
for ph in "TBD" "todo" "?" "unknown" "n/a" "-"; do
  malformed "the placeholder '$ph'" "<!-- craft:demo -->
- step 1 :: a :: data $ph" "malformed:data_placeholder_line_"
done
D="$(plan '<!-- craft:demo -->
- step 1 :: a :: data seeded invoices in the demo database')"; out="$(run "$D")"
expect "… while what exists may start with the word (seeded invoices …)" "$(field "$out" STATE)" "complete"
# review R1-5: the Seed: sub-task covers the step only up to the file's end
D="$(plan '<!-- craft:demo -->
- step 1 :: a :: data seed: a paid invoice → db/S' '- [ ] 1. Seed: a paid invoice → db/S.php')"; out="$(run "$D")"
expect "a sub-task naming a longer file does not cover a truncated one" "$(field "$out" STATE)/$(reasons "$out")" "open/seed_without_subtask:step_1"
cov_ok=yes
for st in '- [ ] 1. `Seed: a paid invoice → db/S.php` — one row' '- [ ] 1. Seed: a paid invoice → db/S.php; both states' \
          '- [ ] 1. write it. Seed: a paid invoice → db/S.php. Done.' '- [ ] 1. (Seed: a paid invoice → db/S.php)'; do
  D="$(plan '<!-- craft:demo -->
- step 1 :: a :: data seed: a paid invoice → db/S.php' "$st")"
  [[ "$(field "$(run "$D")" STATE)" == complete ]] || { cov_ok=no; bad "a delimiter after the file must still cover: $st"; }
done
[[ $cov_ok == yes ]] && ok "… a backtick, ';', a sentence's '.' or ')' after the file still covers it"
malformed "a step line outside the block" '<!-- craft:demo -->
- step 1 :: a :: data none

- step 2 :: b :: data none' "malformed:step_outside_block_line_"
D="$(plan "$VIS"'

```
<!-- craft:demo -->
- step 1 :: decoy :: data none
```')"; out="$(run "$D")"
expect "a demo block in a fence is an example → no_demo_block" "$(reasons "$out")" "no_demo_block"
D="$(plan "$VIS")"
printf '\n## Notes\n\n<!-- craft:demo -->\n- step 1 :: elsewhere :: data none\n' >> "$D/$REL"
out="$(run "$D")"
expect "a marker outside ## Test Strategy is not read" "$(reasons "$out")" "no_demo_block"
D="$(plan "$DEMO")"
python3 - "$D/$REL" <<'PY'
import sys
p = sys.argv[1]; t = open(p).read().replace("\n", "\r\n"); open(p, "w", newline="").write(t)
PY
out="$(run "$D")"
expect "CRLF reads the same" "$(field "$out" OPEN)/$(reasons "$out")" "1/missing:step_2"
grep -q $'\r' <<< "$out" && bad "CRLF: a CR leaked into the output" || ok "… no CR in the output"
before="$(cksum < "$D/$REL")"; run "$D" >/dev/null
[[ "$(cksum < "$D/$REL")" == "$before" ]] && ok "the helper writes nothing" || bad "the helper changed the plan"
out="$(bash "$HELPER" 2>&1)"; rc=$?
[[ $rc -eq 2 && -z "$(field "$out" STATE)" ]] && ok "no argument → exit 2, no STATE=" || bad "usage (rc=$rc)"
out="$(cd "$ROOT" && bash "$HELPER" .claude/plans/nope.md 2>&1)"; rc=$?
[[ $rc -eq 3 && "$out" == *"ERROR=plan_unreadable:"* && -z "$(field "$out" STATE)" ]] && ok "an unreadable plan → exit 3, no STATE=" || bad "unreadable (rc=$rc, got: $out)"

echo "== pins"
pins() { # pins <plan.md> <template> <slice-planner.md> <test.md> <ui-checker.md> <execute.md> → one line per broken pin
  python3 - "$@" <<'PY'
import re, sys
try:
    plan, tpl, planner, test, checker, exe = (re.sub(r"\s+", " ", open(p, encoding="utf-8").read()) for p in sys.argv[1:7])
except OSError as e:
    print("unreadable: %s" % e); sys.exit(0)
broken = []
def need(text, s, why):
    if s not in text: broken.append(why)
m = re.search(r"### 3b\. Demo steps and their data(.*?)### 4\. ", plan)
s3b = m.group(1) if m else ""
for s, why in (("<!-- craft:choice content --> with `AskUserQuestion`", "3b asks with AskUserQuestion, the content in the question"),
               ("(generate it / it exists — the human names it / leave it `missing:`)", "3b's three options"),
               ("no meaningless mutations", "3b: business-coherent data"),
               ("add the sub-task `Seed: <business case> → <file>` in step 4", "3b: seed: needs its sub-task"),
               ("the header of `scripts/demo-steps-state.sh`", "3b points at the one grammar")):
    need(s3b, s, "plan.md " + why)
need(plan, "### P7 — Demo steps covered", "plan.md P7")
need(plan, "Run all seven after the procedure completes", "plan.md counts seven post-assertions")
need(plan, "must print `STATE=none` or `STATE=complete`", "P7 judges the helper's STATE")
need(plan, "`missing: <business case> — generate? which variations?`, never invented", "Subagent Mode: missing, never invented")
need(tpl, "<!-- craft:demo -->", "template names the demo block")
need(tpl, "`scripts/demo-steps-state.sh`; a `seed:` step needs its sub-task", "template points at the grammar")
need(planner, "the visual and demo blocks for an entry that changes a page", "slice-planner names the demo block")
need(test, "**A plan with a demo block**", "test.md 5a takes Try this from the demo block")
need(test, "scripts/demo-steps-state.sh\" <slice-plan>`'s `STEP=` lines", "test.md 5a reads the helper")
need(checker, "never invent other data to get past it", "ui-checker never invents data")
need(checker, "its `<!-- craft:demo -->` block, read by `scripts/demo-steps-state.sh`", "ui-checker's Try this is the demo block")
m = re.search(r"<!-- craft:anchor a3 -->(.*?)<!-- craft:anchor ", exe)
need(m.group(1) if m else "", "`demo-steps-state.sh <slice-plan>`'s `STEP=` lines", "a3's Try this from the demo block")
# review R1-1: the plan gate shows each open demo step and its [Y] footnote names them
m = re.search(r"<!-- craft:anchor output-autopilot -->(.*?)<!-- craft:anchor ", exe)
oa = m.group(1) if m else ""
need(oa, "Demo step <n>: <ACTION> — data: <DATA>", "the plan gate block shows each open demo step")
need(oa, "no check, entry, NEEDS-HUMAN or demo step above is open or failed", "the [Y] footnote names the demo steps")
m = re.search(r"<!-- craft:anchor ap-gate -->(.*?)<!-- craft:anchor ", exe)
need(m.group(1) if m else "", "every open demo step (the block's `Demo step` line)", "ap-gate shows every open demo step")
# review R1-2: an architect's note never answers a missing: step
need(plan, "nor turns a `missing:` demo step into `seed:`", "plan.md: an architect's note never answers missing:")
need(plan, "The human's `[R]` note that answers it", "plan.md: only the human's [R] note turns missing: into seed:")
# review R1-4: P7 only warns
need(plan, "P7 is the exception: it only warns", "plan.md: P7 keeps the closing output a success")
need(plan, "| P7 warns (demo steps open) |", "plan.md: P7's Error Handling row")
print("\n".join(broken))
PY
}
F=("$REPO/commands/plan.md" "$REPO/templates/slice-plan.md.template" "$REPO/agents/slice-planner.md" "$REPO/commands/test.md" "$REPO/agents/ui-checker.md" "$REPO/references/execute.md")
out="$(pins "${F[@]}")"
[[ -z "$out" ]] && ok "plan 3b / P7 / Subagent Mode, template, slice-planner, test 5a, ui-checker, a3 carry the demo block" || bad "pins: $out"
MUT="$ROOT/mut"; mkdir -p "$MUT"
mutate() { # mutate <name> <index into F> <old> <new>
  local i="$2" args=("${F[@]}")
  python3 - "${F[$i]}" "$MUT/$1" "$3" "$4" <<'PY' || { bad "mutated ($1): the text to mutate is not in the file — the fixture checks nothing"; return; }
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
if old not in t:
    sys.exit(1)
open(dst, "w", encoding="utf-8").write(t.replace(old, new, 1))
PY
  args[$i]="$MUT/$1"
  [[ -n "$(pins "${args[@]}")" ]] && ok "mutated ($1) → red" || bad "mutated ($1) stayed green"
}
mutate no-ask 0 "<!-- craft:choice content --> with \`AskUserQuestion\` — the content in the question text: the step" "with a guess: the step"
mutate no-seed-subtask 0 "the sub-task \`Seed: <business case> → <file>\` in step 4" "a sub-task in step 4"
mutate no-p7 0 "### P7 — Demo steps covered" "### P7 — Something else"
mutate invented 0 "generate? which variations?\`, never invented" "generate? which variations?\`, or invented"
mutate tpl-no-demo 1 "<!-- craft:demo -->" "<!-- craft:steps -->"
mutate test-derives 3 "**A plan with a demo block**" "**A plan with steps**"
mutate checker-invents 4 "never invent other data to get past it" "invent data where needed"
mutate gate-no-step-line 5 "Demo step <n>: <ACTION> — data: <DATA>" "Demo: <REASON>"
mutate gate-footnote 5 "no check, entry, NEEDS-HUMAN or demo step above" "no check, entry or NEEDS-HUMAN above"
mutate ap-gate-codes 5 "every open demo step (the block's \`Demo step\` line)" "every REASON="
mutate architect-answers 0 "nor turns a \`missing:\` demo step into \`seed:\`" "and may turn a step into seed:"
mutate any-note 0 "The human's \`[R]\` note that answers it" "An \`[R]\` note that answers it"
mutate p7-fails 0 "P7 is the exception: it only warns" "P7 is no exception"
mutate a3-derives 5 "\`demo-steps-state.sh <slice-plan>\`'s \`STEP=\` lines" "the trigger's steps"

echo
echo "RESULT: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
