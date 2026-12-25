#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# visual-demo.sh — the acceptance demo in a visible browser (D44 → The hand-over, slice-119).
#
# WHY ------------------------------------------------------------------------
# After every check passed the human may watch the agent walk the scenarios "like a film" before the merge question.
# That needs a server, a visible window, a recording and — whatever happens in between — all of it closed again. Held
# in prose, the cleanup is what gets forgotten; here every way out of `start` that is no started demo cleans up itself,
# and `stop` can be run at any time.
#
# WHAT -----------------------------------------------------------------------
#   visual-demo.sh start --project <root> --plan <plan> --url <first page>
#       closes a demo an interrupted run left open, starts the plan's `server` line (visual-measure.sh --serve), opens
#       <first page> in the visible window and starts the recording. Prints
#         DEMO=started | cannot-run
#         REASON=            cannot-run: server:<why> · browser:<why> · session:<why> · no_evidence_dir · python3_missing —
#                            nothing is left running
#         SAVE_CMD=          with session: the command that saves the login again
#         RECORDING=<path relative to the project> | none      with started
#         RECORDING_REASON=  with none: why (no ffmpeg …) — the demo runs unrecorded, the caller says so
#   visual-demo.sh step --project <root> --plan <plan> -- <command> [args…]
#       one browser command of the demo, through visual-browser.sh --demo (its allowlist: open, click, fill, snapshot …;
#       `close` and `record` are refused here, they belong to stop and start). Its output, then STEP=ok, or STEP=failed
#       with REASON= — a step that failed is never a step shown.
#   visual-demo.sh stop --project <root> --plan <plan>
#       ends the recording, closes the window, stops the server; idempotent, safe without a start. Prints
#         DEMO=stopped | incomplete        incomplete: REASON= names what may still run
#         RECORDING=<path relative to the project> | none      this demo's recording
#
# <plan> is an epic plan (or a slice plan) with a `<!-- craft:visual -->` block under <root>/.claude/plans/; its ID is
# the file name's `epic-<NNN>` / `slice-<NNN>`. State: .craft/visual/<id>/demo-state (`open recorded`, `open
# unrecorded`, `closed`), rewritten, never removed; the recording is .craft/visual/<id>/demo.webm, a later demo writes
# over it. Exit 0 with an answer (a failed step included), 2 usage.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BROWSER="$SCRIPT_DIR/visual-browser.sh"
MEASURE="$SCRIPT_DIR/visual-measure.sh"
usage() { echo "usage: visual-demo.sh start --project <root> --plan <plan> --url <first page> | step --project <root> --plan <plan> -- <command> [args…] | stop --project <root> --plan <plan>" >&2; exit 2; }

ACTION="${1:-}"; [[ "$ACTION" =~ ^(start|step|stop)$ ]] || usage; shift
PROJECT="" PLAN="" URL=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) [[ $# -ge 2 ]] || usage; PROJECT="$2"; shift 2 ;;
    --plan) [[ $# -ge 2 ]] || usage; PLAN="$2"; shift 2 ;;
    --url) [[ $# -ge 2 && "$ACTION" == start ]] || usage; URL="$2"; shift 2 ;;
    --) shift; break ;;
    *) usage ;;
  esac
done
[[ -n "$PROJECT" && -d "$PROJECT" && -n "$PLAN" ]] || usage
case "$ACTION" in start) [[ -n "$URL" && $# -eq 0 ]] || usage ;; step) [[ $# -ge 1 ]] || usage ;; stop) [[ $# -eq 0 ]] || usage ;; esac
PROJECT="$(cd "$PROJECT" && pwd -P)"
case "$PLAN" in /*) ;; *) PLAN="$PROJECT/$PLAN" ;; esac
[[ -f "$PLAN" ]] || { echo "ERROR=plan_unreadable" >&2; exit 2; }
[[ "$(basename "$PLAN")" =~ ^((epic|slice)-[0-9]+)- ]] || { echo "ERROR=plan_id" >&2; exit 2; }
ID="${BASH_REMATCH[1]}"
REL=".craft/visual/$ID"; EVDIR="$PROJECT/$REL"; STATE="$EVDIR/demo-state"; FILM="$REL/demo.webm"

browser() { bash "$BROWSER" --demo --project "$PROJECT" --slice "$ID" -- "$@"; }
serve() { bash "$MEASURE" --serve "$1" --project "$PROJECT" "$PLAN" 2>/dev/null; }
field() { sed -n "s/^$1=//p" <<< "$2" | head -n 1; }
why() { grep -v '^[[:space:]]*$' <<< "$1" | grep -v '^SAVE_CMD=' | head -n 1 | tr -d '\r'; }   # the first line that says something
state() { [[ -f "$STATE" ]] && head -n 1 "$STATE" || echo closed; }

RECORDED=none LEFT=""
shut_down() { # recording, window, server — in that order, each tried whatever the one before did
  local was out
  RECORDED=none LEFT=""
  was="$(state)"
  if [[ "$was" == open* ]]; then
    if [[ "$was" == "open recorded" ]]; then
      if out="$(browser record stop 2>&1)" && [[ -s "$PROJECT/$FILM" ]]; then RECORDED="$FILM"; fi
    fi
    if out="$(browser close 2>&1)"; then echo closed > "$STATE"; else LEFT="browser:$(why "$out")"; fi
  fi
  out="$(serve stop)"
  case "$(field SERVER "$out")" in
    stopped|none) ;;
    *) LEFT="${LEFT:+$LEFT, }server:$(field REASON "$out") pgid:$(field PGID "$out")" ;;
  esac
}
cannot_run() { # cannot_run <reason> [<save command>] — nothing stays open
  shut_down
  printf 'DEMO=cannot-run\nREASON=%s\n' "$1${LEFT:+ — still running: $LEFT}"
  [[ -n "${2:-}" ]] && printf 'SAVE_CMD=%s\n' "$2"
  exit 0
}

case "$ACTION" in
  start)
    command -v python3 >/dev/null 2>&1 || { printf 'DEMO=cannot-run\nREASON=python3_missing\n'; exit 0; }
    [[ -d "$EVDIR" ]] || { printf 'DEMO=cannot-run\nREASON=no_evidence_dir\n'; exit 0; }
    trap 'shut_down; exit 143' TERM INT HUP
    shut_down
    [[ -z "$LEFT" ]] || { printf 'DEMO=cannot-run\nREASON=%s\n' "$LEFT"; exit 0; }
    out="$(serve start)"
    case "$(field SERVER "$out")" in started|none) ;; *) cannot_run "server:$(field REASON "$out")" ;; esac
    echo "open unrecorded" > "$STATE"
    out="$(browser open "$URL" 2>&1)"; rc=$?
    [[ $rc -ne 5 ]] || cannot_run "session:$(field SESSION "$out")" "$(field SAVE_CMD "$out")"
    [[ $rc -eq 0 ]] || cannot_run "browser:$(why "$out")"
    if out="$(browser record start 2>&1)"; then
      echo "open recorded" > "$STATE"
      printf 'DEMO=started\nRECORDING=%s\n' "$FILM"
    else
      printf 'DEMO=started\nRECORDING=none\nRECORDING_REASON=%s\n' "$(why "$out")"
    fi ;;
  step)
    [[ "$(state)" == open* ]] || { printf 'STEP=failed\nREASON=no_demo_open\n'; exit 0; }
    case "$1" in close|record) printf 'STEP=failed\nREASON=refused:%s\n' "$1"; exit 0 ;; esac
    out="$(browser "$@" 2>&1)"; rc=$?
    [[ -n "$out" ]] && printf '%s\n' "$out"
    if [[ $rc -eq 0 ]]; then echo "STEP=ok"; else printf 'STEP=failed\nREASON=%s\n' "$(why "$out")"; fi ;;
  stop)
    shut_down
    if [[ -z "$LEFT" ]]; then echo "DEMO=stopped"; else printf 'DEMO=incomplete\nREASON=%s\n' "$LEFT"; fi
    printf 'RECORDING=%s\n' "$RECORDED" ;;
esac
