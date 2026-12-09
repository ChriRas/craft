#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# reference-section.sh — print one anchored section of a reference file (slice-099, epic-008).
#
# WHY ------------------------------------------------------------------------
# A lean command (epic-007's /craft:prime, epic-008's routers) keeps only what every run needs and reads the rules of
# the one case it is in from references/<command>.md. context-mode cuts any one tool output above about 4 KB, so the
# command must get exactly one section, whole — not the file, not a fragment. Before this helper prime.md carried its
# own awk line for that; every lean command reads its sections through this one reader instead.
#
# WHAT -----------------------------------------------------------------------
#   reference-section.sh <file> <anchor>
#
# The FORMAT of a reference file, defined here once:
#   - an anchor is a line that is exactly `<!-- craft:anchor <anchor> -->` (<anchor>: lower-case letters, digits, `-`);
#     a trailing CR is ignored;
#   - the line directly below an anchor is a Markdown heading (`##`, `###`, … — two or more `#` and a space);
#   - the SECTION is that heading and every line after it up to, not including, the next heading of ANY level, the
#     next anchor line, or the end of the file. Sub-headings therefore end a section: a part that must not be shown
#     with the rest (references/prime.md's `#### 4h. Removing the tap`) sits under a heading of its own, and a case
#     longer than one section is several anchors, read in order;
#   - lines inside an example region (scripts/example-regions.sh: a fence, a multi-line HTML comment block) are never
#     anchors and never headings.
#
# OUTPUT (stdout): the section, every line as in the file but without a trailing CR, trailing blank lines dropped.
# On an error ONE line, `ERROR=<reason>:<detail>`, and nothing else:
#   file_missing:<file>                    the file does not exist or cannot be read
#   unclosed_fence:<line>                  a fence that never closes (example-regions.sh report) — nothing after it
#                                          could be judged
#   anchor_not_found:<anchor>              no anchor line names it
#   anchor_ambiguous:<anchor>              more than one anchor line names it
#   anchor_not_above_heading:<anchor>      the line below the anchor is no heading
#   helper_missing:example-regions.sh      the example-region helper is not next to this script
#
# The size limit a section must keep (3,900 bytes) is the harness's (scripts/test-reference-sections.sh), not checked
# here: a reader that refused an over-long section would leave the command with nothing. It WRITES NOTHING.
# bash 3.2-compatible; no python3.
#
# EXIT: 0 ok · 1 ERROR= · 2 usage.

set -u
LC_ALL=C; export LC_ALL   # [a-z] ranges must not match capitals under a collating locale (bash 3.2)

usage() { echo "usage: reference-section.sh <file> <anchor>" >&2; exit 2; }
[ $# -eq 2 ] || usage
FILE="$1"
ANCHOR="$2"
case "$ANCHOR" in ''|*[!a-z0-9-]*) usage ;; esac

HERE="$(cd "$(dirname "$0")" && pwd)"
RG="$HERE/example-regions.sh"
[ -f "$RG" ] || { echo "ERROR=helper_missing:example-regions.sh"; exit 1; }
[ -f "$FILE" ] && [ -r "$FILE" ] || { echo "ERROR=file_missing:$FILE"; exit 1; }

unclosed="$(bash "$RG" report markdown "$FILE" 2>/dev/null)"
case "$unclosed" in
  UNCLOSED=*) line="${unclosed#UNCLOSED=}"; echo "ERROR=unclosed_fence:${line%% *}"; exit 1 ;;
esac
blank="$(bash "$RG" blank markdown "$FILE" 2>/dev/null)" || { echo "ERROR=file_missing:$FILE"; exit 1; }

# File 1 is the blanked view (decides what is an anchor or a heading), file 2 the file itself (what is printed).
printf '%s\n' "$blank" | awk -v want="<!-- craft:anchor $ANCHOR -->" -v a="$ANCHOR" '
  NR == FNR { b[FNR] = $0; sub(/\r$/, "", b[FNR]); next }
  {
    o = $0; sub(/\r$/, "", o); orig[FNR] = o; last = FNR
    if (b[FNR] == want) { cnt++; at = FNR }
  }
  END {
    if (cnt == 0) { print "ERROR=anchor_not_found:" a; exit 1 }
    if (cnt > 1)  { print "ERROR=anchor_ambiguous:" a; exit 1 }
    if (b[at + 1] !~ /^##+ /) { print "ERROR=anchor_not_above_heading:" a; exit 1 }
    e = at + 1
    for (i = at + 2; i <= last; i++) {
      if (b[i] ~ /^<!-- craft:anchor [a-z0-9-]+ -->$/ || b[i] ~ /^##+ /) break
      e = i
    }
    while (e > at + 1 && orig[e] ~ /^[ \t]*$/) e--
    for (i = at + 1; i <= e; i++) print orig[i]
  }
' - "$FILE"
