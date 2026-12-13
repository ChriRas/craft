#!/usr/bin/env bash
#
# craft — test-reference-sections.sh (slice-099, epic-008)
#
# Covers scripts/reference-section.sh, the one reader of an anchored section of references/<command>.md, and holds
# EVERY reference file to the format that reader's header defines:
#   - the reader on fixtures: each boundary (the next heading of any level, the next anchor, the end of the file), an
#     anchor inside a fence or a multi-line HTML comment block (no anchor), CRLF input, every ERROR= reason with exit 1
#     and nothing else on stdout, usage errors (exit 2), read-only, and the same answers under a real /bin/bash 3.2;
#   - every references/*.md: at least one anchor, each anchor line well-formed and unique, directly above a heading,
#     and each section — read through the reader — at most 3,900 bytes (context-mode cuts one tool output above about
#     4 KB). No exemption;
#   - the pins: commands/prime.md reads its sections through the reader (no awk extraction line of its own), and
#     scripts/test-prime-report.sh measures them through it with no size exemption;
#   - mutated copies that must go red, and the unchanged tree as a positive control.
#   - the section map of a lean router (slice-100): a command with a `## Sections` heading names every anchor of its
#     references/<command>.md there as a list item "- `<anchor>` — …", and every such item is an anchor (both
#     directions); and each router stays at or below the size declared in ROUTER_MAX;
#     in a router's reference every heading after the first anchor sits directly below an anchor (slice-104);
#     a router is commands/<c>.md, or — for a reference with no command of its name — skills/<c>/SKILL.md: the workflow
#     skill is the router of references/workflow.md (slice-105);
# Which anchors a command without a map must have is that command's own harness (prime: test-prime-report).
# It writes nothing outside its own mktemp directory (removed on exit).

set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
HELPER="$REPO/scripts/reference-section.sh"
RG="$REPO/scripts/example-regions.sh"
MAX=3900

PASS=0; FAIL=0
ok()  { printf '  PASS  %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL  %s\n' "$1"; FAIL=$((FAIL + 1)); }

ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT

# expect <name> <expected stdout> <expected rc> <shell> <file> <anchor>
# The comparison is exact: a sentinel keeps every trailing newline the reader prints (a bare $(...) would strip them, and
# a reader that kept trailing blank lines would stay green). Non-empty output ends in exactly one newline.
expect() {
  local name="$1" want="$2" wrc="$3" sh="$4"; shift 4
  local out rc
  out="$("$sh" "$HELPER_UNDER_TEST" "$@" 2>/dev/null; rc=$?; printf x; exit $rc)"; rc=$?; out="${out%x}"
  [[ -n "$want" ]] && want="$want"$'\n'
  if [[ "$out" == "$want" && "$rc" -eq "$wrc" ]]; then ok "$name"
  else bad "$name (rc=$rc, want $wrc)"; printf '%s\n' "$out" | sed 's/^/        got | /' | head -12; fi
}
HELPER_UNDER_TEST="$HELPER"

# ---------------------------------------------------------------------------------------------------- fixtures
F="$ROOT/fx"; mkdir -p "$F"
cat > "$F/fx.md" <<'EOF'
# Reference fixture

Intro text, not a section.

<!-- craft:anchor alpha -->
## Alpha
alpha body

### Alpha sub
sub body ends alpha
<!-- craft:anchor alpha-2 -->
## Alpha two
alpha two body
<!-- craft:anchor beta -->
### Beta
beta 1
```bash
## not a heading
<!-- craft:anchor fenced -->
```
beta 2

<!-- craft:anchor gamma -->
#### Gamma
gamma body
<!-- craft:anchor delta -->
## Delta
delta 1
<!--
<!-- craft:anchor hidden -->
## hidden
-->
delta 2


EOF
A_ALPHA=$'## Alpha\nalpha body'
A_ALPHA2=$'## Alpha two\nalpha two body'
A_BETA=$'### Beta\nbeta 1\n```bash\n## not a heading\n<!-- craft:anchor fenced -->\n```\nbeta 2'
A_GAMMA=$'#### Gamma\ngamma body'
A_DELTA=$'## Delta\ndelta 1\n<!--\n<!-- craft:anchor hidden -->\n## hidden\n-->\ndelta 2'

printf '<!-- craft:anchor twice -->\n## One\na\n<!-- craft:anchor twice -->\n## Two\nb\n' > "$F/ambiguous.md"
printf '<!-- craft:anchor loose -->\nno heading here\n## Later\n' > "$F/loose.md"
printf '<!-- craft:anchor ok -->\n## Ok\ntext\n\n```bash\nnever closed\n' > "$F/unclosed.md"
sed 's/$/\r/' "$F/fx.md" > "$F/crlf.md"

reader_cases() {   # <shell> <label>
  local sh="$1" l="$2"
  expect "$l: a section ends at a deeper sub-heading"           "$A_ALPHA" 0 "$sh" "$F/fx.md" alpha
  expect "$l: an anchor whose name is another's prefix is not ambiguous" "$A_ALPHA" 0 "$sh" "$F/fx.md" alpha
  expect "$l: the longer name finds its own section"          "$A_ALPHA2" 0 "$sh" "$F/fx.md" alpha-2
  expect "$l: a section ends at the next anchor; a fence is kept" "$A_BETA" 0 "$sh" "$F/fx.md" beta
  expect "$l: a #### section"                                    "$A_GAMMA" 0 "$sh" "$F/fx.md" gamma
  expect "$l: the last section runs to the end, blanks dropped; a comment block is kept" "$A_DELTA" 0 "$sh" "$F/fx.md" delta
  expect "$l: an anchor inside a fence is none"      "ERROR=anchor_not_found:fenced" 1 "$sh" "$F/fx.md" fenced
  expect "$l: an anchor inside a comment block is none" "ERROR=anchor_not_found:hidden" 1 "$sh" "$F/fx.md" hidden
  expect "$l: an unknown anchor"                     "ERROR=anchor_not_found:nope"   1 "$sh" "$F/fx.md" nope
  expect "$l: CRLF input reads like LF"              "$A_BETA" 0 "$sh" "$F/crlf.md" beta
  expect "$l: CRLF, the last section"                "$A_DELTA" 0 "$sh" "$F/crlf.md" delta
  expect "$l: a doubled anchor"                      "ERROR=anchor_ambiguous:twice" 1 "$sh" "$F/ambiguous.md" twice
  expect "$l: an anchor with no heading below"       "ERROR=anchor_not_above_heading:loose" 1 "$sh" "$F/loose.md" loose
  expect "$l: an unclosed fence"                     "ERROR=unclosed_fence:5" 1 "$sh" "$F/unclosed.md" ok
  expect "$l: a missing file"                        "ERROR=file_missing:$F/none.md" 1 "$sh" "$F/none.md" alpha
  expect "$l: usage — one argument"                  "" 2 "$sh" "$F/fx.md"
  expect "$l: usage — an anchor with capitals"       "" 2 "$sh" "$F/fx.md" Alpha
  expect "$l: usage — an anchor with a space"        "" 2 "$sh" "$F/fx.md" "a b"
}

echo "== the reader"
reader_cases bash "bash"
cp "$HELPER" "$ROOT/lonely.sh"
out="$(bash "$ROOT/lonely.sh" "$F/fx.md" alpha 2>/dev/null)"; rc=$?
[[ "$out" == "ERROR=helper_missing:example-regions.sh" && $rc -eq 1 ]] && ok "the example-region helper missing" \
  || bad "the example-region helper missing (rc=$rc: $out)"
sum_before="$(cd "$F" && cksum * | sort)"
bash "$HELPER" "$F/fx.md" beta >/dev/null 2>&1; bash "$HELPER" "$F/ambiguous.md" twice >/dev/null 2>&1
[[ "$(cd "$F" && cksum * | sort)" == "$sum_before" && "$(ls "$F" | wc -l | tr -d ' ')" -eq 5 ]] \
  && ok "the reader writes nothing" || bad "the reader changed or added a file"

if [[ -x /bin/bash ]] && /bin/bash -c '[ "${BASH_VERSINFO[0]}" -lt 4 ]'; then
  echo "== the reader under /bin/bash 3.2"
  reader_cases /bin/bash "bash 3.2"
else
  ok "no /bin/bash 3.2 on this machine — the 3.2 run is skipped"
fi

# ------------------------------------------------------------------------------------ every reference file
# check_refs <references dir> — prints one ERR line per violation, nothing when the format holds.
check_refs() {
  local dir="$1" f a out rc n names
  for f in "$dir"/*.md; do
    [[ -f "$f" ]] || { echo "ERR no reference file in $dir"; continue; }
    names="$(bash "$RG" blank markdown "$f" 2>/dev/null | sed 's/\r$//' | grep -E '^[[:space:]]*<!-- *craft:anchor')"
    [[ -n "$names" ]] || { echo "ERR ${f##*/} has no anchor"; continue; }
    printf '%s\n' "$names" | grep -vxE '<!-- craft:anchor [a-z0-9-]+ -->' | sed "s|^|ERR ${f##*/}: malformed anchor line: |"
    for a in $(printf '%s\n' "$names" | grep -xE '<!-- craft:anchor [a-z0-9-]+ -->' | awk '{print $3}' | sort -u); do
      out="$(bash "$HELPER" "$f" "$a" 2>&1)"; rc=$?
      if [[ $rc -ne 0 ]]; then echo "ERR ${f##*/}: $out"; continue; fi
      n="$(printf '%s\n' "$out" | wc -c | tr -d ' ')"
      [[ "$n" -le "$MAX" ]] || echo "ERR ${f##*/}: section $a is $n bytes, over $MAX"
    done
  done
}

echo "== every references/*.md"
errs="$(check_refs "$REPO/references")"
if [[ -z "$errs" ]]; then
  for f in "$REPO"/references/*.md; do
    ok "${f#$REPO/}: $(grep -cxE '<!-- craft:anchor [a-z0-9-]+ -->' "$f") anchors, unique, above a heading, each ≤ $MAX bytes"
  done
else
  bad "the reference files break the format"; printf '%s\n' "$errs" | sed 's/^/        | /'
fi

# ---------------------------------------------------------------------------------------- the routers' maps
# The size each lean router may have, "<command> <bytes>" — set per slice in its plan (design record lean-commands.md).
ROUTER_MAX='
review 8000
commit 15000
execute 20000
onboard 8000
workflow 15000
'
# router_rel <repo-like root> <c>: the router of references/<c>.md, relative to the root — commands/<c>.md, or
# skills/<c>/SKILL.md when no command of that name exists (the workflow skill, slice-105).
router_rel() {
  if [[ ! -f "$1/commands/$2.md" && -f "$1/skills/$2/SKILL.md" ]]; then echo "skills/$2/SKILL.md"; else echo "commands/$2.md"; fi
}
# map_errs <repo-like root>: one ERR line per broken map or router size.
map_errs() {
  local root="$1" ref c cmd rel map anchors a max n
  for ref in "$root"/references/*.md; do
    c="${ref##*/}"; c="${c%.md}"; rel="$(router_rel "$root" "$c")"; cmd="$root/$rel"
    [[ -f "$cmd" ]] && grep -q '^## Sections$' "$cmd" || continue
    map="$(bash "$RG" blank markdown "$cmd" 2>/dev/null | sed 's/\r$//' \
      | awk '/^## Sections$/ {f=1; next} f && /^## / {exit} f' | sed -nE 's/^- `([a-z0-9-]+)` — .*/\1/p' | sort)"
    anchors="$(bash "$RG" blank markdown "$ref" 2>/dev/null | sed 's/\r$//' | sed -nE 's/^<!-- craft:anchor ([a-z0-9-]+) -->$/\1/p' | sort)"
    for a in $anchors; do grep -qx "$a" <<<"$map" || echo "ERR $rel: anchor $a is missing from its ## Sections map"; done
    for a in $map; do grep -qx "$a" <<<"$anchors" || echo "ERR $rel: map item $a is no anchor of references/$c.md"; done
    [[ "$(printf '%s\n' "$map" | sort | uniq -d)" == "" ]] || echo "ERR $rel: a map item twice"
    # A heading no anchor opens ends the section above it, so the reader drops what follows (slice-104 review R1-1):
    # in a router's reference every heading after the first anchor sits directly below an anchor. (references/prime.md
    # keeps unanchored headings on purpose — it is no router's reference.)
    bash "$RG" blank markdown "$ref" 2>/dev/null | sed 's/\r$//' | awk -v r="references/$c.md" '
      /^<!-- craft:anchor [a-z0-9-]+ -->$/ { seen = 1; prev = "a"; next }
      seen && /^##+ / && prev != "a" { print "ERR " r ":" NR ": a heading no anchor opens — it cuts the section above it short" }
      { prev = "" }'
    max="$(awk -v c="$c" '$1 == c {print $2}' <<<"$ROUTER_MAX")"
    [[ -n "$max" ]] || { echo "ERR $rel: a router with no ROUTER_MAX entry"; continue; }
    n="$(wc -c < "$cmd" | tr -d ' ')"
    [[ "$n" -le "$max" ]] || echo "ERR $rel is $n bytes, over its $max"
  done
  # A router ROUTER_MAX names must carry the map, or the loop above would skip it and check nothing (review R1-5).
  for c in $(awk 'NF {print $1}' <<<"$ROUTER_MAX"); do
    [[ -f "$root/references/$c.md" ]] || { echo "ERR references/$c.md: ROUTER_MAX names $c, it has no reference"; continue; }
    rel="$(router_rel "$root" "$c")"
    grep -q '^## Sections$' "$root/$rel" 2>/dev/null || echo "ERR $rel: ROUTER_MAX names it, it has no ## Sections map"
  done
}
echo "== the routers' section maps"
errs="$(map_errs "$REPO")"
if [[ -z "$errs" ]]; then
  for c in $(awk 'NF {print $1}' <<<"$ROUTER_MAX"); do
    ok "$(router_rel "$REPO" "$c"): its ## Sections map names every anchor of references/$c.md and no other; $(wc -c < "$REPO/$(router_rel "$REPO" "$c")" | tr -d ' ') bytes ≤ $(awk -v c="$c" '$1 == c {print $2}' <<<"$ROUTER_MAX")"
  done
else
  bad "the routers' maps"; printf '%s\n' "$errs" | sed 's/^/        | /'
fi

# --------------------------------------------------------------------------------------------------- pins
echo "== pins"
pin_errs() {   # <prime.md> <test-prime-report.sh>
  grep -q 'scripts/reference-section.sh' "$1" || echo "ERR prime.md does not read its sections through reference-section.sh"
  grep -qE "awk .*craft:anchor" "$1" && echo "ERR prime.md carries an awk extraction line of its own"
  grep -q 'reference-section.sh' "$2" || echo "ERR test-prime-report.sh does not measure through reference-section.sh"
  grep -q 'abort_anchor' "$2" && echo "ERR test-prime-report.sh still exempts a section from the size limit"
}
# /craft:onboard borrows tool-health and runs its probes itself (commands/onboard.md Step 1): the section must keep the
# helper's plugin-root path, the always-exit-0 probe command and the not-found outcome (slice-099 review R1-1).
onboard_errs() {   # <references/prime.md>
  local s; s="$(bash "$HELPER" "$1" tool-health 2>&1)" || { echo "ERR tool-health unreadable: $s"; return; }
  grep -qF '${CLAUDE_PLUGIN_ROOT}/scripts/check-toolchain.sh' <<<"$s" || echo "ERR tool-health does not name the helper's plugin-root path"
  grep -qF 'always exits 0' <<<"$s" || echo "ERR tool-health lost the always-exit-0 probe"
  grep -qF 'echo "HELPER=not-found"' <<<"$s" || echo "ERR tool-health lost the probe command"
}
errs="$(onboard_errs "$REPO/references/prime.md")"
[[ -z "$errs" ]] && ok "tool-health keeps what /craft:onboard runs from it (helper path, probe command)" \
  || { bad "tool-health for onboard"; printf '%s\n' "$errs" | sed 's/^/        | /'; }
errs="$(pin_errs "$REPO/commands/prime.md" "$REPO/scripts/test-prime-report.sh")"
[[ -z "$errs" ]] && ok "prime.md and test-prime-report.sh go through the reader, no exemption" \
  || { bad "pins"; printf '%s\n' "$errs" | sed 's/^/        | /'; }

# ---------------------------------------------------------------------------------------------- mutations
echo "== mutations (must go red)"
M="$ROOT/m"
ref_red() {   # <label> — the mutated copy is in $M/references
  [[ -n "$(check_refs "$M/references")" ]] && ok "RED as it must: $1" || bad "stayed green: $1"
  rm -rf "$M"
}
# Only the file each mutation changes: every anchor of every reference costs two example-regions runs (slice-101).
fresh() { mkdir -p "$M/references"; cp "$REPO/references/prime.md" "$M/references/"; }
first="$(grep -m1 -oE '^<!-- craft:anchor [a-z0-9-]+ -->$' "$REPO/references/prime.md")"

fresh; printf '\n%s\n## Again\ntext\n' "$first" >> "$M/references/prime.md"; ref_red "a doubled anchor"
fresh; printf '\n<!-- craft:anchor stray -->\nplain text, no heading\n' >> "$M/references/prime.md"; ref_red "an anchor not above a heading"
fresh; { printf '\n<!-- craft:anchor huge -->\n## Huge\n'; for i in $(seq 1 100); do printf 'line %03d of a section that grows past the limit\n' "$i"; done; } >> "$M/references/prime.md"
ref_red "a section over $MAX bytes"
fresh; printf '\n<!-- craft:anchor Bad_Name -->\n## Bad\n' >> "$M/references/prime.md"; ref_red "a malformed anchor line"
fresh; printf '\n```bash\nnever closed\n' >> "$M/references/prime.md"; ref_red "an unclosed fence"
fresh; printf '# Notes\nno anchor at all\n' > "$M/references/empty.md"; ref_red "a reference file without an anchor"

map_red() {   # <label> — the mutated copy is in $M
  [[ -n "$(map_errs "$M")" ]] && ok "RED as it must: $1" || bad "stayed green: $1"
  rm -rf "$M"
}
mfresh() {   # every router ROUTER_MAX names, with its reference: a copy missing one would go red for that alone
  local c rel
  mkdir -p "$M/commands" "$M/references"
  for c in $(awk 'NF {print $1}' <<<"$ROUTER_MAX"); do
    rel="$(router_rel "$REPO" "$c")"; mkdir -p "$M/${rel%/*}"
    cp "$REPO/$rel" "$M/$rel"; cp "$REPO/references/$c.md" "$M/references/"
  done
}
mfresh; [[ -z "$(map_errs "$M")" ]] && ok "control: an unmutated copy of the routers is green" || bad "control: an unmutated copy went red — every map mutation below is meaningless"; rm -rf "$M"
mfresh; sed '/^- `step-3-present` — /d' "$REPO/commands/review.md" > "$M/commands/review.md"; map_red "an anchor missing from the review map"
mfresh; sed 's/^- `step-3-present` — /- `step-3-gone` — /' "$REPO/commands/review.md" > "$M/commands/review.md"; map_red "a map item that is no anchor"
mfresh; head -c 9000 /dev/zero | tr '\0' 'x' >> "$M/commands/review.md"; map_red "the review router over its size"
mfresh; sed 's/^## Sections$/## Sections (in order)/' "$REPO/commands/review.md" > "$M/commands/review.md"; map_red "the review router's ## Sections heading renamed"
mfresh; printf '<!-- craft:anchor extra-step -->\n### Extra\ntext\n' >> "$M/references/review.md"; map_red "a new anchor the map does not name"
mfresh; awk '{print} /^### Step 3 — Present the findings$/ {print ""; print "#### A stray sub-heading"}' "$REPO/references/review.md" > "$M/references/review.md"
map_red "a heading inside a router's reference that no anchor opens"
W="skills/workflow/SKILL.md"
mfresh; sed '/^- `pause-record` — /d' "$REPO/$W" > "$M/$W"; map_red "an anchor missing from the workflow skill's map"
mfresh; sed 's/^- `pause-record` — /- `pause-gone` — /' "$REPO/$W" > "$M/$W"; map_red "a workflow map item that is no anchor"
mfresh; head -c 16000 /dev/zero | tr '\0' 'x' >> "$M/$W"; map_red "the workflow skill over its size"
mfresh; printf '<!-- craft:anchor extra-rule -->\n### Extra\ntext\n' >> "$M/references/workflow.md"; map_red "a new workflow anchor the skill's map does not name"

cp "$REPO/commands/prime.md" "$ROOT/prime.md"
printf "   awk -v a='<anchor>' '\$0 ~ \"craft:anchor \" a \" \" {f=1; next}' references/prime.md\n" >> "$ROOT/prime.md"
[[ -n "$(pin_errs "$ROOT/prime.md" "$REPO/scripts/test-prime-report.sh")" ]] && ok "RED as it must: prime.md with an awk line again" \
  || bad "stayed green: prime.md with an awk line"
sed 's/scripts\/reference-section\.sh/scripts\/other.sh/g' "$REPO/commands/prime.md" > "$ROOT/prime.md"
[[ -n "$(pin_errs "$ROOT/prime.md" "$REPO/scripts/test-prime-report.sh")" ]] && ok "RED as it must: prime.md without the reader" \
  || bad "stayed green: prime.md without the reader"
{ cat "$REPO/scripts/test-prime-report.sh"; echo 'abort_anchor=tool-health'; } > "$ROOT/tpr.sh"
[[ -n "$(pin_errs "$REPO/commands/prime.md" "$ROOT/tpr.sh")" ]] && ok "RED as it must: an exemption back in test-prime-report.sh" \
  || bad "stayed green: an exemption in test-prime-report.sh"

sed 's/`<helper>` is `${CLAUDE_PLUGIN_ROOT}\/scripts\/check-toolchain.sh`; else/`<helper>` is/' "$REPO/references/prime.md" > "$ROOT/rp.md"
[[ -n "$(onboard_errs "$ROOT/rp.md")" ]] && ok "RED as it must: tool-health without the helper's plugin-root path" \
  || bad "stayed green: tool-health without the plugin-root path"

helper_red() {   # <label> <mutated helper> <file> <anchor> <the right answer>
  local out; cp "$RG" "$ROOT/mh/example-regions.sh"
  out="$(bash "$2" "$3" "$4" 2>/dev/null)"
  [[ "$out" != "$5" ]] && ok "RED as it must: $1" || bad "stayed green: $1"
}
mkdir -p "$ROOT/mh"
sed 's/b\[i\] ~ \/\^##+ \//0/' "$HELPER" > "$ROOT/mh/r.sh"
helper_red "the reader runs past a sub-heading" "$ROOT/mh/r.sh" "$F/fx.md" alpha "$A_ALPHA"
sed 's/printf .%s\\n. "\$blank" | awk/cat "$FILE" | awk/' "$HELPER" > "$ROOT/mh/r.sh"
helper_red "the reader ignores example regions" "$ROOT/mh/r.sh" "$F/fx.md" beta "$A_BETA"
sed 's/sub(\/\\r\$\/, "", o); //' "$HELPER" > "$ROOT/mh/r.sh"
helper_red "the reader keeps the CR" "$ROOT/mh/r.sh" "$F/crlf.md" gamma "$A_GAMMA"
HELPER_UNDER_TEST="$ROOT/mh/r.sh"
red_expect() {   # <label> <mutated helper> <expect args…> — the reader case must FAIL against the mutant
  local label="$1" before="$FAIL" p="$PASS"; cp "$2" "$ROOT/mh/r.sh"; shift 2
  expect "$@" >/dev/null; if [[ "$FAIL" -gt "$before" ]]; then FAIL="$before"; PASS="$p"; ok "RED as it must: $label"
  else PASS="$p"; bad "stayed green: $label"; fi
}
sed '/while (e > at + 1/d' "$HELPER" > "$ROOT/mh/keep.sh"
red_expect "the reader keeps trailing blank lines" "$ROOT/mh/keep.sh" "x" "$A_DELTA" 0 bash "$F/fx.md" delta
sed 's/if (b\[FNR\] == want)/if (index(b[FNR], "craft:anchor " a))/' "$HELPER" > "$ROOT/mh/sub.sh"
red_expect "the reader matches an anchor by substring" "$ROOT/mh/sub.sh" "x" "$A_ALPHA" 0 bash "$F/fx.md" alpha
HELPER_UNDER_TEST="$HELPER"

echo
echo "reference-sections: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
