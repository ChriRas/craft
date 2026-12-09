#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# knowledge-index.sh — the project knowledge as an index, not as full reads (slice-097, epic-007).
#
# WHY ------------------------------------------------------------------------
# /craft:prime and /craft:plan read intent.md, rules.md and roadmap.md in full (this repo: about 73 KB), and
# context-mode cuts any one tool output above about 4 KB — a full read either fills the window or arrives as a
# fragment. The index names every `##` section with its line number, so a phase reads the section it needs by its
# range; the two sections every phase needs — rules.md's Tabus and Code Conventions — come along in full.
#
# WHAT -----------------------------------------------------------------------
#   knowledge-index.sh [--project <root>] [--budget <bytes>]
#
#   --project   the project root (default CLAUDE_PROJECT_DIR, else the cwd).
#   --budget    the most bytes the whole output may have (default 3900 — under context-mode's ~4 KB cut).
#
# OUTPUT (stdout), paths relative to the project root:
#   KNOWLEDGE=<path> LINES=<n> BYTES=<n>          one per knowledge file, in the order intent, rules, roadmap
#   HEADING=<path>:<line> <heading>               one per `##` heading of that file (### and deeper are not indexed;
#                                                 a heading inside an example region — example-regions.sh — is none)
#   SECTION=<path>:<from>-<to> <heading>          a section in full: its lines follow unchanged, from its heading to
#   END_SECTION=<heading>                         the last non-blank line before the next `##` heading
#   SECTION_RANGE=<path>:<from>-<to> <heading>    a section that does not fit the budget: read that range instead
#   ⚠ <...>                                       a missing section; an unclosed fence (example-regions.sh report);
#                                                 the sections given only as a range; the headings left out
#   ERROR=<reason>                                intent.md or rules.md missing, or a helper missing (exit 1)
#
# The budget holds for the whole output, by priority: the KNOWLEDGE lines, every section's range and every ⚠ line
# always; then the Tabus in full (the one part that must always be loaded), then the headings in file order, then Code
# Conventions in full — each while it fits; a section left out stays a SECTION_RANGE=, headings left out are counted
# in one ⚠ line. roadmap.md is optional: absent, it gets no line. It WRITES NOTHING. bash 3.2-compatible; no python3.
#
# EXIT: 0 ok · 1 ERROR= · 2 usage.

set -u

PROJECT="${CLAUDE_PROJECT_DIR:-$PWD}"
BUDGET=3900
while [ $# -gt 0 ]; do
  case "$1" in
    --project) [ $# -ge 2 ] || { echo "ERROR=--project needs a value"; exit 2; }; PROJECT="$2"; shift 2 ;;
    --budget)  [ $# -ge 2 ] || { echo "ERROR=--budget needs a value"; exit 2; }; BUDGET="$2"; shift 2 ;;
    *) echo "ERROR=unknown argument: $1"; exit 2 ;;
  esac
done
case "$BUDGET" in ''|*[!0-9]*) echo "ERROR=--budget must be a number"; exit 2 ;; esac

HERE="$(cd "$(dirname "$0")" && pwd)"
RG="$HERE/example-regions.sh"
[ -f "$RG" ] || { echo "ERROR=scripts/example-regions.sh not found"; exit 1; }

INTENT=".claude/project/intent.md"
RULES=".claude/project/rules.md"
ROADMAP=".claude/project/roadmap.md"
for f in "$INTENT" "$RULES"; do
  [ -f "$PROJECT/$f" ] || { echo "ERROR=$f missing — the project is not onboarded"; exit 1; }
done

NL='
'
bytes() { printf '%s' "$1" | wc -c | tr -d ' '; }

# The `##` headings of a blanked file: "<line>\t<heading>", CR and trailing blanks stripped.
headings() {
  printf '%s\n' "$1" | awk '{ sub(/\r$/, ""); sub(/[ \t]+$/, "") } /^## / { print NR "\t" $0 }'
}

# Collect: one KNOWLEDGE line per file, its headings, an unclosed-fence warning.
TAB="$(printf '\t')"
NF_=0; NH=0
FIX_WARN=""; RULES_BLANK=""
for f in "$INTENT" "$RULES" "$ROADMAP"; do
  [ -f "$PROJECT/$f" ] || continue
  blank="$(bash "$RG" blank markdown "$PROJECT/$f" 2>/dev/null)" || { echo "ERROR=example-regions.sh could not read $f"; exit 1; }
  [ "$f" = "$RULES" ] && RULES_BLANK="$blank"
  unclosed="$(bash "$RG" report markdown "$PROJECT/$f" 2>/dev/null | sed -n 's/^UNCLOSED=\([0-9]*\).*/\1/p' | head -n 1)"
  [ -n "$unclosed" ] && FIX_WARN="$FIX_WARN""⚠ $f:$unclosed opens a fence that never closes — no heading after it is indexed$NL"
  FILE[$NF_]="$f"
  KL[$NF_]="KNOWLEDGE=$f LINES=$(awk 'END { print NR }' "$PROJECT/$f") BYTES=$(wc -c < "$PROJECT/$f" | tr -d ' ')"
  while IFS="$TAB" read -r n h; do
    [ -z "$n" ] && continue
    HF[$NH]=$NF_; HT[$NH]="HEADING=$f:$n $h"; NH=$((NH + 1))
  done <<EOF
$(headings "$blank")
EOF
  NF_=$((NF_ + 1))
done

# The wanted sections: full text and range line each (or a missing-section warning).
RULES_HEADINGS="$(headings "$RULES_BLANK")"
RULES_TOTAL="$(awk 'END { print NR }' "$PROJECT/$RULES")"
NS=0
for want in "## Tabus (Anti-Patterns)" "## Code Conventions"; do
  from=""; next=""
  while IFS="$TAB" read -r n h; do
    [ -z "$n" ] && continue
    if [ -n "$from" ] && [ -z "$next" ]; then next="$n"; fi
    [ -z "$from" ] && [ "$h" = "$want" ] && from="$n"
  done <<EOF
$RULES_HEADINGS
EOF
  if [ -z "$from" ]; then
    FIX_WARN="$FIX_WARN""⚠ $RULES has no \`$want\` section$NL"
    continue
  fi
  [ -n "$next" ] && to=$((next - 1)) || to="$RULES_TOTAL"
  # trim trailing blank lines
  while [ "$to" -gt "$from" ] && [ -z "$(sed -n "${to}p" "$PROJECT/$RULES" | tr -d '\r[:space:]')" ]; do to=$((to - 1)); done
  SN[$NS]="$want"; SR[$NS]="$from-$to"
  SFULL[$NS]="SECTION=$RULES:$from-$to $want$NL$(sed -n "${from},${to}p" "$PROJECT/$RULES")${NL}END_SECTION=$want$NL"
  SRANGE[$NS]="SECTION_RANGE=$RULES:$from-$to $want$NL"
  SIN[$NS]=no
  NS=$((NS + 1))
done

# The budget, by priority: the KNOWLEDGE lines, every section as a range and every ⚠ line are always printed (plus
# 300 bytes for the two summary ⚠ lines); then the Tabus in full, then the headings in file order, then Code
# Conventions in full — each only while the whole output stays within the budget.
used=$(( 300 + $(bytes "$FIX_WARN") ))
i=0; while [ $i -lt $NF_ ]; do used=$((used + $(bytes "${KL[$i]}") + 1)); i=$((i + 1)); done
i=0; while [ $i -lt $NS ]; do used=$((used + $(bytes "${SRANGE[$i]}"))); i=$((i + 1)); done
upgrade() { # <section index> — print it in full when that still fits
  local d=$(( $(bytes "${SFULL[$1]}") - $(bytes "${SRANGE[$1]}") ))
  if [ $((used + d)) -le "$BUDGET" ]; then SIN[$1]=yes; used=$((used + d)); fi
}
[ "$NS" -gt 0 ] && [ "${SN[0]}" = "## Tabus (Anti-Patterns)" ] && upgrade 0
SHOWN=0; CUT_FILES=""
i=0; while [ $i -lt $NH ]; do
  b=$(( $(bytes "${HT[$i]}") + 1 ))
  if [ "$SHOWN" -eq "$i" ] && [ $((used + b)) -le "$BUDGET" ]; then used=$((used + b)); SHOWN=$((SHOWN + 1))
  else case " $CUT_FILES " in *" ${FILE[${HF[$i]}]} "*) ;; *) CUT_FILES="${CUT_FILES:+$CUT_FILES }${FILE[${HF[$i]}]}" ;; esac
  fi
  i=$((i + 1))
done
i=0; while [ $i -lt $NS ]; do [ "${SIN[$i]}" = no ] && [ "${SN[$i]}" != "## Tabus (Anti-Patterns)" ] && upgrade $i; i=$((i + 1)); done
# a Tabus that did not fit before the headings may not get in after them: the order is the priority

OUT=""
i=0; while [ $i -lt $NF_ ]; do
  OUT="$OUT${KL[$i]}$NL"
  j=0; while [ $j -lt $SHOWN ]; do [ "${HF[$j]}" -eq $i ] && OUT="$OUT${HT[$j]}$NL"; j=$((j + 1)); done
  i=$((i + 1))
done
RANGED=""; RANGED_NAMES=""
i=0; while [ $i -lt $NS ]; do
  if [ "${SIN[$i]}" = yes ]; then OUT="$OUT${SFULL[$i]}"
  else
    OUT="$OUT${SRANGE[$i]}"
    RANGED="${RANGED:+$RANGED, }${SR[$i]}"
    RANGED_NAMES="${RANGED_NAMES:+$RANGED_NAMES / }${SN[$i]#\#\# }"
  fi
  i=$((i + 1))
done
WARN="$FIX_WARN"
[ -n "$RANGED" ] && WARN="$WARN""⚠ $RANGED_NAMES exceed the index budget — read $RULES lines $RANGED$NL"
[ "$SHOWN" -lt "$NH" ] && WARN="$WARN""⚠ $((NH - SHOWN)) more headings exceed the index budget — grep -n '^## ' $CUT_FILES$NL"
printf '%s%s' "$OUT" "$WARN"
exit 0
