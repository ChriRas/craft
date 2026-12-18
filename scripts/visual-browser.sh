#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# visual-browser.sh — the ui-checker agent's one door to agent-browser (D44, epic-009 entry `ui-checker`, slice-114).
#
# WHY ------------------------------------------------------------------------
# The ui-checker walks a slice's Try-this steps in a real browser. An agent told in prose not to print cookies or
# local storage, not to restore the human's session and not to save one over it is trusted, not checked — and a
# rule held only in prose did not hold before (the visual-check design record, cause 2). So the agent reaches the
# browser only through this wrapper, which lets a call through only when every part of it is on a short list of
# what walking and looking needs, runs it in a session of its own with none of the human's session settings, and
# judges it against the user's deny / ask rules first — a wrapper must never be a way around a rule on
# `agent-browser` (D34).
#
# WHAT -----------------------------------------------------------------------
#   visual-browser.sh --dropped-env
#       prints, one per line, the AGENT_BROWSER_* variables no CRAFT browser call inherits from the human's
#       environment: those that would save or reuse a session, load another config file or drive the human's own
#       browser. THE one definition: scripts/visual-measure.sh reads its list from here.
#   visual-browser.sh --neutral-config <root>
#       (re)writes <root>/.craft/visual/neutral-config.json as `{}` and prints its path. Every CRAFT browser call
#       passes it as `--config`, which agent-browser loads INSTEAD of ~/.agent-browser/config.json and a working
#       directory's ./agent-browser.json — the human's own config (a profile, autoConnect, cdp, restore) never
#       applies (slice-114 review R1-1). Written afresh before every call, so a file written over it does not last.
#       THE one definition: scripts/visual-measure.sh calls it. Exit 3 when <root>/.craft/visual/ does not exist.
#   visual-browser.sh --project <root> --slice <slice-id> -- <command> [args…]
#       runs `agent-browser --config <neutral config> --session craft-ui-checker-<slice-id> <command> [args…]` with
#       its working directory in <root>/.craft/visual/<slice-id>/ (visual-measure.sh made it and its self-ignoring
#       .gitignore), its exit status and output passed through.
#
# Let through — everything else is refused:
#   commands   open <http(s) URL | file:// URL inside the project that the secrets guard lets a Read through> —
#              exactly that one argument —,
#              snapshot, click, dblclick, type, fill, press, keyboard, hover, focus, check, uncheck, select,
#              scroll, scrollintoview, wait, back, forward, reload, errors, is, find,
#              screenshot [selector] <path inside the evidence directory> — at most two positionals, the path last,
#              flags --full / --annotate only —, close (this session only),
#              get text|title|url|count|box|styles, set viewport|media
#   flags      -i --interactive -c --compact -d --depth --full --annotate --load --text --url --exact --json --name
#              (any other argument starting with `-` is refused: a global flag such as --restore, --profile,
#              --cdp or --session, `wait --fn` — script by another name — and anything unknown)
# Refused, among others: cookies, storage, state, eval, requests, har, auth, connect, upload, download,
# clipboard, `get value` / `attr` / `html`, `set credentials` / `headers`. Doubt is refusal.
#
# Exit: agent-browser's own status; 4 refused (stderr `REFUSED=<why>`, nothing ran); 2 usage.
# Reads nothing secret, writes nothing but what agent-browser writes (a screenshot into the evidence directory).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MATCHER="$SCRIPT_DIR/permission-rule-match.sh"
GUARD="$(dirname "$SCRIPT_DIR")/hooks/secrets-guard.sh"

# THE list (see --dropped-env). scripts/test-visual-measure.sh holds visual-measure.sh to it.
DROPPED_ENV=(AGENT_BROWSER_RESTORE AGENT_BROWSER_RESTORE_SAVE AGENT_BROWSER_SESSION AGENT_BROWSER_SESSION_NAME
  AGENT_BROWSER_STATE AGENT_BROWSER_PROFILE AGENT_BROWSER_AUTO_CONNECT AGENT_BROWSER_CDP AGENT_BROWSER_PROVIDER
  AGENT_BROWSER_COLOR_SCHEME AGENT_BROWSER_CONFIG AGENT_BROWSER_NAMESPACE)
NEUTRAL_CONFIG_REL=".craft/visual/neutral-config.json"
neutral_config() { # neutral_config <root> — write the empty config, print its path; 1 without .craft/visual/
  [[ -d "$1/.craft/visual" ]] || return 1
  printf '{}\n' > "$1/$NEUTRAL_CONFIG_REL" || return 1
  printf '%s\n' "$1/$NEUTRAL_CONFIG_REL"
}

if [[ "${1:-}" == --dropped-env ]]; then
  printf '%s\n' "${DROPPED_ENV[@]}"
  exit 0
fi

if [[ "${1:-}" == --neutral-config ]]; then
  [[ -n "${2:-}" && -d "$2" ]] || { echo "usage: visual-browser.sh --neutral-config <root>" >&2; exit 2; }
  neutral_config "$(cd "$2" && pwd -P)" || { echo "ERROR=no_visual_dir" >&2; exit 3; }
  exit 0
fi

usage() { echo "usage: visual-browser.sh --dropped-env | --neutral-config <root> | --project <root> --slice <slice-id> -- <command> [args…]" >&2; exit 2; }
refuse() { echo "REFUSED=$1" >&2; exit 4; }

PROJECT="" SLICE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) PROJECT="${2:-}"; shift 2 ;;
    --slice) SLICE="${2:-}"; shift 2 ;;
    --) shift; break ;;
    *) usage ;;
  esac
done
[[ -n "$PROJECT" && -d "$PROJECT" && -n "$SLICE" && $# -ge 1 ]] || usage
[[ "$SLICE" =~ ^[a-z0-9][a-z0-9-]*$ ]] || refuse "slice_id:$SLICE"
PROJECT="$(cd "$PROJECT" && pwd -P)"
EVDIR="$PROJECT/.craft/visual/$SLICE"
[[ -d "$EVDIR" && -f "$PROJECT/.craft/visual/.gitignore" ]] || refuse "no_evidence_dir:.craft/visual/$SLICE (run visual-measure.sh first)"
EVDIR="$(cd "$EVDIR" && pwd -P)"
SESSION="craft-ui-checker-$SLICE"

inside() { # inside <path> <dir> — the resolved path lies in dir (the path need not exist yet)
  python3 -c 'import os,sys; p=os.path.realpath(sys.argv[1]); d=os.path.realpath(sys.argv[2]); sys.exit(0 if os.path.commonpath([p,d])==d else 1)' "$1" "$2" 2>/dev/null
}

cmd="$1"; shift
case "$cmd" in
  snapshot|click|dblclick|type|fill|press|keyboard|hover|focus|check|uncheck|select|scroll|scrollintoview|wait|back|forward|reload|errors|is|find) ;;
  open)
    [[ $# -eq 1 ]] || refuse "open:one_url_only"
    url="$1"
    case "$url" in
      http://*|https://*) ;;
      file://*)
        fpath="$(python3 -c 'import sys,urllib.parse,urllib.request,os; print(os.path.realpath(urllib.request.url2pathname(urllib.parse.urlsplit(sys.argv[1]).path)))' "$url" 2>/dev/null)" \
          || refuse "open:file_url_unreadable"
        inside "$fpath" "$PROJECT" || refuse "open:file_outside_project"
        # the screenshot of a file is its content in the context: the secrets guard judges it as a Read
        event="$(python3 -c 'import json,sys; print(json.dumps({"hook_event_name":"PreToolUse","tool_name":"Read","session_id":"craft-visual-browser","tool_input":{"file_path":sys.argv[1]},"cwd":sys.argv[2]}))' "$fpath" "$PROJECT")"
        verdict="$(CLAUDE_PROJECT_DIR="$PROJECT" bash "$GUARD" <<< "$event" 2>/dev/null)"; rc=$?
        [[ $rc -eq 0 && -z "$verdict" ]] || refuse "open:secret_file"
        ;;
      *) refuse "open:url_scheme" ;;
    esac ;;
  screenshot)
    # usage: screenshot [selector] [path] — the path is the LAST positional; a flag here takes no value
    pos=()
    for a in "$@"; do
      case "$a" in --full|--annotate) ;; -*) refuse "screenshot:flag:$a" ;; *) pos+=("$a") ;; esac
    done
    [[ ${#pos[@]} -ge 1 ]] || refuse "screenshot:no_path (a path inside .craft/visual/$SLICE/)"
    [[ ${#pos[@]} -le 2 ]] || refuse "screenshot:too_many_arguments"
    shot="${pos[${#pos[@]}-1]}"
    case "$shot" in /*) ;; *) shot="$PROJECT/$shot" ;; esac
    inside "$shot" "$EVDIR" || refuse "screenshot:path_outside_evidence_dir"
    ;;
  close) ;;
  get) case "${1:-}" in text|title|url|count|box|styles) ;; *) refuse "get:${1:-none}" ;; esac ;;
  set) case "${1:-}" in viewport|media) ;; *) refuse "set:${1:-none}" ;; esac ;;
  *) refuse "command:$cmd" ;;
esac
for a in "$@"; do
  case "$a" in
    -i|--interactive|-c|--compact|-d|--depth|--full|--annotate|--load|--text|--url|--exact|--json|--name) ;;
    -*) refuse "flag:$a" ;;
  esac
done
# A screenshot path relative to the project is handed on absolute: agent-browser runs in the evidence directory.
if [[ "$cmd" == screenshot ]]; then
  args=(); n=0
  for a in "$@"; do
    if [[ "$a" != -* ]]; then
      n=$((n + 1))
      if [[ $n -eq ${#pos[@]} ]]; then case "$a" in /*) args+=("$a") ;; *) args+=("$PROJECT/$a") ;; esac; continue; fi
    fi
    args+=("$a")
  done
  set -- "${args[@]}"
fi

# The user's deny / ask rules judge the call (D34), in both forms: as it runs, and as a rule names it —
# `agent-browser open:*` must hold although the session flag stands before `open`. Doubt refuses.
CONFIG="$(neutral_config "$PROJECT")" || refuse "no_neutral_config:$NEUTRAL_CONFIG_REL"
full=(agent-browser --config "$CONFIG" --session "$SESSION" "$cmd" "$@")
bare=(agent-browser "$cmd" "$@")
for form in full bare; do
  declare -n words="$form"
  printf -v shown '%q ' "${words[@]}"
  m="$(bash "$MATCHER" --project "$PROJECT" --command "${shown% }" 2>/dev/null)"
  grep -qx 'MATCH=no' <<< "$m" || refuse "rule:$(sed -n 's/^RULE=//p;s/^REASON=//p' <<< "$m" | head -n 1)"
  unset -n words
done

unset_args=()
for v in "${DROPPED_ENV[@]}"; do unset_args+=(-u "$v"); done
cd "$EVDIR" || refuse "no_evidence_dir"
exec env "${unset_args[@]}" "${full[@]}"
