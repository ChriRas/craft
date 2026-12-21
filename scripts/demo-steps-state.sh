#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# demo-steps-state.sh — does every demo step of a slice name the data it needs? (slice-118, D44 → Test data)
#
# WHY ------------------------------------------------------------------------
# An autopilot run reported an epic done although a function was unreachable with the test data the project held
# (design record visual-check.md, defect 3): nothing asked, while planning, whether every step the human would try has
# its data. The demo steps used to be derived from the trigger only when a slice landed (a3), when nobody could check
# the data any more. Now the plan carries them, each with its data, and this helper is the one reader: the plan gate
# (scripts/plan-gate-state.sh → DEMO_OPEN) and /craft:plan read its answer; nothing stores a flag.
#
# WHAT -----------------------------------------------------------------------
#   demo-steps-state.sh <slice-plan>
#
# Run from the project root (CLAUDE_PROJECT_DIR, else the cwd); the plan path is relative to it.
#
# THE BLOCK — the grammar, defined here and nowhere else:
#   In `## Test Strategy`, a marker line `<!-- craft:demo -->` (on its own line, never inside a fence — example regions
#   are scripts/example-regions.sh's answer), then — no blank or other line between — one line per step:
#
#     - step <n> :: <what the human does> :: data <the data the step needs>
#
#   <n> counts 1, 2, 3 … in order. <the data the step needs> is one of:
#     none                                   the step needs no data (an empty form, a static page)
#     missing: <business case>               the data does not exist yet and nobody decided — OPEN
#     seed: <business case> → <file>        the slice generates it: covered only while `## Sub-Tasks` holds a sub-task
#                                            whose text carries `Seed: <business case> → <file>` (a bullet and the
#                                            indented lines below it read as one) — else OPEN
#     <anything else>                        what exists and the step relies on (a paid invoice with its receipt in
#                                            the demo seed) — covered
#   A business case hangs together (a payment with its receipt, a booking with its customer): no meaningless mutations
#   (D44 → Decided flow). The marker without a step, a second marker, a line of another shape inside the block, a
#   numbering gap, an empty data part, a kind word in another spelling (`Missing:`, `seed` without its colon, `None`),
#   a placeholder for data (`tbd`, `todo`, `?`, `unknown`, `n/a`, `-`), or a `- step ` line outside the block in
#   `## Test Strategy` is MALFORMED — doubt, which counts open.
#   A `Seed:` sub-task covers a step only when its text ends right after `<file>` or goes on with a space, a backtick,
#   `;`, `,`, `)` or a sentence's `.` — `→ db/S` is not covered by `→ db/S.php`.
#
#   A plan whose `## Test Strategy` carries a `<!-- craft:visual -->` block (the slice changes a page) needs a demo
#   block: without one it is OPEN (no_demo_block). Without either block nothing is required.
#
# OUTPUT (stdout, exit 0):
#   STEP=<n> KIND=none|exists|missing|seed COVERED=yes|no ACTION=<what the human does> DATA=<the data part as written>
#                                                     one per well-formed step, in order (not for a malformed block)
#   STATE=none|complete|open|malformed               none: neither block · complete: every step covered
#   OPEN=<n>                                          REASON= lines counted; 0 only for none / complete
#   REASON=<r>                                        one per open thing: no_demo_block · missing:step_<n> ·
#                                                     seed_without_subtask:step_<n> · malformed:<what>
# Errors (stderr, nothing on stdout): exit 2 usage · exit 3 plan_unreadable:<path> · exit 4 helper_missing:<name>.
# A caller that gets no STATE= line treats the plan as open: doubt never passes.
#
# Read-only. bash ≥ 5 (scripts/ baseline), no python3: scripts/plan-gate-state.sh calls it.

set -uo pipefail

die() { echo "ERROR=$2" >&2; exit "$1"; }
[[ $# -eq 1 && -n "$1" ]] || die 2 "usage: demo-steps-state.sh <slice-plan>"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REGIONS="$SCRIPT_DIR/example-regions.sh"
[[ -f "$REGIONS" ]] || die 4 "helper_missing:example-regions.sh"
cd "${CLAUDE_PROJECT_DIR:-$PWD}" 2>/dev/null || die 3 "plan_unreadable:$1"
PLAN="$1"
[[ -f "$PLAN" && -r "$PLAN" ]] || die 3 "plan_unreadable:$PLAN"
TEXT="$(bash "$REGIONS" blank markdown "$PLAN" 2>/dev/null)" || die 3 "plan_unreadable:$PLAN"
TEXT="${TEXT//$'\r'/}"

mapfile -t L <<< "$TEXT"
MARKER='<!-- craft:demo -->'
VISUAL='<!-- craft:visual -->'
STEP_RE='^- step ([0-9]+) :: (.+) :: data (.*)$'
OUTSIDE_RE='^[[:space:]>]*- step '
SEED_RE='^seed:[[:space:]]*[^[:space:]].* → [^[:space:]]'
KIND_SLIP_RE='^(missing|seed)([[:space:]]*:|[[:space:]]|$)'
PLACEHOLDER_RE='^(tbd|todo|\?+|unknown|n/a|-+)$'
SEED_END_RE='^($|[[:space:]`;,)]|\.([[:space:]]|$))'

section=""; demo_markers=(); visual=0; subtasks=(); cur=""
ts_lines=()
for i in "${!L[@]}"; do
  line="${L[$i]}"
  if [[ "$line" =~ ^##\  ]]; then
    [[ -n "$cur" ]] && subtasks+=("$cur"); cur=""
    section="${line#\#\# }"; section="${section%"${section##*[![:space:]]}"}"
    continue
  fi
  case "$section" in
    "Test Strategy")
      ts_lines+=("$i")
      trimmed="${line#"${line%%[![:space:]]*}"}"; trimmed="${trimmed%"${trimmed##*[![:space:]]}"}"
      [[ "$trimmed" == "$MARKER" ]] && demo_markers+=("$i")
      [[ "$trimmed" == "$VISUAL" ]] && visual=1
      ;;
    "Sub-Tasks")
      if [[ "$line" =~ ^-\ \[[\ xX]\]\  ]]; then
        [[ -n "$cur" ]] && subtasks+=("$cur"); cur="$line"
      elif [[ -n "$cur" && "$line" =~ ^[[:space:]]+[^[:space:]] ]]; then
        t="${line#"${line%%[![:space:]]*}"}"; cur="$cur $t"
      else
        [[ -n "$cur" ]] && subtasks+=("$cur"); cur=""
      fi
      ;;
  esac
done
[[ -n "$cur" ]] && subtasks+=("$cur")

reasons=(); steps=()
if (( ${#demo_markers[@]} == 0 )); then
  if (( visual )); then
    echo "STATE=open"; echo "OPEN=1"; echo "REASON=no_demo_block"
  else
    echo "STATE=none"; echo "OPEN=0"
  fi
  exit 0
fi
if (( ${#demo_markers[@]} > 1 )); then
  reasons+=("malformed:${#demo_markers[@]}_markers")
else
  m="${demo_markers[0]}"; j=$((m + 1)); want=1
  declare -A inblock=([$m]=1)
  while (( j < ${#L[@]} )) && [[ "${L[$j]}" == "- "* ]]; do
    inblock[$j]=1
    if [[ "${L[$j]}" =~ $STEP_RE ]]; then
      n="${BASH_REMATCH[1]}" action="${BASH_REMATCH[2]}" data="${BASH_REMATCH[3]}"
      data="${data%"${data##*[![:space:]]}"}"
      if [[ "$n" != "$want" ]]; then
        reasons+=("malformed:numbering_line_$((j + 1))")
      elif [[ -z "$data" ]]; then
        reasons+=("malformed:no_data_line_$((j + 1))")
      elif [[ "$data" == seed:* && ! "$data" =~ $SEED_RE ]]; then
        reasons+=("malformed:seed_needs_business_case_and_file_line_$((j + 1))")
      elif [[ "$data" =~ ^missing:[[:space:]]*$ ]]; then
        reasons+=("malformed:missing_needs_business_case_line_$((j + 1))")
      elif [[ "${data,,}" =~ $KIND_SLIP_RE && "$data" != missing:* && "$data" != seed:* ]] \
        || [[ "${data,,}" == none && "$data" != none ]]; then
        reasons+=("malformed:data_kind_spelling_line_$((j + 1))")
      elif [[ "${data,,}" =~ $PLACEHOLDER_RE ]]; then
        reasons+=("malformed:data_placeholder_line_$((j + 1))")
      else
        steps+=("$n"$'\t'"$action"$'\t'"$data")
      fi
      want=$((want + 1))
    else
      reasons+=("malformed:line_$((j + 1))")
    fi
    j=$((j + 1))
  done
  (( want == 1 )) && reasons+=("malformed:no_steps")
  for k in "${ts_lines[@]}"; do
    [[ -n "${inblock[$k]:-}" ]] && continue
    [[ "${L[$k]}" =~ $OUTSIDE_RE ]] && reasons+=("malformed:step_outside_block_line_$((k + 1))")
  done
fi

if (( ${#reasons[@]} > 0 )); then
  echo "STATE=malformed"; echo "OPEN=${#reasons[@]}"
  printf 'REASON=%s\n' "${reasons[@]}"
  exit 0
fi

# seed_covers <sub-task text> <needle> — the needle occurs, ending at the text's end or before a delimiter
seed_covers() {
  local rest="$1"
  while [[ "$rest" == *"$2"* ]]; do
    rest="${rest#*"$2"}"
    [[ "$rest" =~ $SEED_END_RE ]] && return 0
  done
  return 1
}

for s in "${steps[@]}"; do
  IFS=$'\t' read -r n action data <<< "$s"
  covered=yes
  case "$data" in
    none) kind=none ;;
    missing:*) kind=missing; covered=no; reasons+=("missing:step_$n") ;;
    seed:*)
      kind=seed
      bc="${data#seed:}"; bc="${bc#"${bc%%[![:space:]]*}"}"
      covered=no
      for t in "${subtasks[@]}"; do seed_covers "$t" "Seed: $bc" && { covered=yes; break; }; done
      [[ "$covered" == yes ]] || reasons+=("seed_without_subtask:step_$n")
      ;;
    *) kind=exists ;;
  esac
  echo "STEP=$n KIND=$kind COVERED=$covered ACTION=$action DATA=$data"
done
if (( ${#reasons[@]} > 0 )); then
  echo "STATE=open"; echo "OPEN=${#reasons[@]}"
  printf 'REASON=%s\n' "${reasons[@]}"
else
  echo "STATE=complete"; echo "OPEN=0"
fi
