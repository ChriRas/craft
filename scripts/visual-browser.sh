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
#   visual-browser.sh --action-policy <root> measure|measure-form|checker|login|demo
#       (re)writes <root>/.craft/visual/action-policy-<kind>.json — agent-browser's action policy, `default: deny`
#       with an allowlist of exactly the actions that kind issues — and prints its path (slice-115). THE one
#       definition of the four lists: scripts/visual-measure.sh passes the `measure` one on every call, this wrapper the
#       `checker` one, scripts/visual-login.sh the `login` one. On 0.41.0 the policy matches agent-browser's internal action names (`navigate`, `gettext`,
#       `evaluate`, `cookies_get` …), not the categories its newer docs name — a category list blocked nothing (probed,
#       slice-115). An action a newer version renames is denied: the check fails closed into cannot-run, never open. A
#       malformed or missing policy denies every action. Neither list holds cookies_get / storage_get / state_save /
#       state_load or anything that sets them; only `measure` holds `evaluate` (its own fixed script). Written afresh
#       before every call, like the neutral config. Exit 3 when <root>/.craft/visual/ does not exist.
#   visual-browser.sh --demo --project <root> --slice <id> -- <command> [args…]
#       the acceptance demo's calls (slice-119; scripts/visual-demo.sh is the caller): the same allowlist, rules, login
#       and config, but in a session of its own (`craft-demo-<id>`), in a visible window (`--headed --input-mode smooth`)
#       and under the `demo` policy — the checker's actions plus recording_start / recording_stop. Only here is `record`
#       a command: `record start` records to <evidence directory>/demo.webm with the pointer shown, `record stop` ends
#       it; neither takes a path or a flag from the caller. Every call of one demo carries the same launch flags: a call
#       with another value relaunches the browser on a blank page (0.41.0). Test-only:
#       CRAFT_TEST_VISUAL_DEMO_HEADLESS=1 drops --headed.
#   visual-browser.sh --project <root> --slice <slice-id> -- <command> [args…]
#       runs `agent-browser --config <neutral config> --action-policy <checker policy> --session
#       craft-ui-checker-<slice-id> [<login flags>] <command> [args…]` with its working directory in
#       <root>/.craft/visual/<slice-id>/ (visual-measure.sh made it and its self-ignoring .gitignore), its exit status
#       and output passed through. The login comes from the slice's own plan — the one <root>/.claude/plans/<slice-id>-*.md
#       (none or several: refused) — as `scripts/visual-measure.sh --login` reads it, never from the caller: a block
#       with a login line adds `--restore <key> --restore-save never --restore-check-text|url <value>` (a malformed one
#       is refused); a `login :: form` line (slice-121) is typed in by scripts/visual-form-login.sh before the session's
#       first call. With a restored login, the call's output is held back until agent-browser's `restore: <status>` line on
#       stderr says `loaded`; any other status, or none, prints `SESSION=expired|missing|not-restored:<status>` and
#       the `SAVE_CMD=` visual-measure.sh gives on stderr, and exits 5 — the page behind an expired session (a login
#       form) never reaches the checker as if it were the slice's page. `close` alone passes with its own exit status: it
#       shows no page, and a window behind an expired session must still be known as closed (slice-119).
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
# Exit: agent-browser's own status; 4 refused (stderr `REFUSED=<why>`, nothing ran); 5 the login's session not
# restored (stderr `SESSION=` and `SAVE_CMD=`, stdout held back), or its form login not done (`SESSION=login-<refused|
# failed|lost>:<reason>`, no SAVE_CMD=); 2 usage.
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

# THE four allowlists (see --action-policy), agent-browser's internal action names as 0.41.0 reports them. `launch` is
# in each: a launch option (`--headed`, `--allow-file-access` …) makes agent-browser send an explicit `launch` the policy
# judges, while a plain start is implicit and never judged (probed on 0.41.0, slice-115 Phase 5: visual-login.sh's
# headed save was denied). It starts the browser and reads nothing.
MEASURE_ACTIONS=(launch navigate waitforloadstate emulatemedia viewport evaluate screenshot close)
MEASURE_FORM_ACTIONS=("${MEASURE_ACTIONS[@]}" wait waitforurl url fill press click)   # one policy per session: a changed one restarts the browser
LOGIN_ACTIONS=(launch navigate wait waitforurl close)
CHECKER_ACTIONS=(launch navigate snapshot click dblclick type fill press keyboard hover focus check uncheck select scroll
  scrollintoview wait waitforurl waitforloadstate back forward reload errors isvisible isenabled ischecked getbytext
  getbyrole getbylabel getbyplaceholder getbyalttext getbytitle getbytestid nth screenshot close gettext title url
  count boundingbox styles viewport emulatemedia)
DEMO_ACTIONS=("${CHECKER_ACTIONS[@]}" recording_start recording_stop)
action_policy() { # action_policy <root> <measure|measure-form|checker|login|demo> — write the policy, print its path; 1 without .craft/visual/
  local root="$1" kind="$2" f list=() a sep=""
  [[ -d "$root/.craft/visual" ]] || return 1
  case "$kind" in measure) list=("${MEASURE_ACTIONS[@]}") ;; measure-form) list=("${MEASURE_FORM_ACTIONS[@]}") ;; checker) list=("${CHECKER_ACTIONS[@]}") ;; login) list=("${LOGIN_ACTIONS[@]}") ;; demo) list=("${DEMO_ACTIONS[@]}") ;; *) return 2 ;; esac
  f="$root/.craft/visual/action-policy-$kind.json"
  { printf '{"default":"deny","allow":['; for a in "${list[@]}"; do printf '%s"%s"' "$sep" "$a"; sep=","; done; printf ']}\n'; } > "$f" || return 1
  printf '%s\n' "$f"
}

if [[ "${1:-}" == --action-policy ]]; then
  [[ -n "${2:-}" && -d "$2" && "${3:-}" =~ ^(measure|measure-form|checker|login|demo)$ ]] || { echo "usage: visual-browser.sh --action-policy <root> measure|measure-form|checker|login|demo" >&2; exit 2; }
  action_policy "$(cd "$2" && pwd -P)" "$3" || { echo "ERROR=no_visual_dir" >&2; exit 3; }
  exit 0
fi

if [[ "${1:-}" == --dropped-env ]]; then
  printf '%s\n' "${DROPPED_ENV[@]}"
  exit 0
fi

if [[ "${1:-}" == --neutral-config ]]; then
  [[ -n "${2:-}" && -d "$2" ]] || { echo "usage: visual-browser.sh --neutral-config <root>" >&2; exit 2; }
  neutral_config "$(cd "$2" && pwd -P)" || { echo "ERROR=no_visual_dir" >&2; exit 3; }
  exit 0
fi

usage() { echo "usage: visual-browser.sh --dropped-env | --neutral-config <root> | --action-policy <root> measure|measure-form|checker|login|demo | [--demo] --project <root> --slice <slice-id> -- <command> [args…]" >&2; exit 2; }
refuse() { echo "REFUSED=$1" >&2; exit 4; }

PROJECT="" SLICE="" DEMO=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) PROJECT="${2:-}"; shift 2 ;;
    --slice) SLICE="${2:-}"; shift 2 ;;
    --demo) DEMO=1; shift ;;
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
SESSION="craft-ui-checker-$SLICE" KIND=checker window=()
if [[ -n "$DEMO" ]]; then
  SESSION="craft-demo-$SLICE" KIND=demo window=(--headed --input-mode smooth)
  [[ -n "${CRAFT_TEST_VISUAL_DEMO_HEADLESS:-}" ]] && window=(--input-mode smooth)
fi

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
  record)
    [[ -n "$DEMO" ]] || refuse "command:record"
    [[ $# -eq 1 && "$1" =~ ^(start|stop)$ ]] || refuse "record:start_or_stop_only" ;;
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

# The recording's place and its pointer are this wrapper's, never the caller's.
[[ "$cmd" == record && "$1" == start ]] && set -- start "$EVDIR/demo.webm" --cursor

# The user's deny / ask rules judge the call (D34), in both forms: as it runs, and as a rule names it —
# `agent-browser open:*` must hold although the session flag stands before `open`. Doubt refuses.
CONFIG="$(neutral_config "$PROJECT")" || refuse "no_neutral_config:$NEUTRAL_CONFIG_REL"
POLICY="$(action_policy "$PROJECT" "$KIND")" || refuse "no_action_policy:.craft/visual/action-policy-$KIND.json"

# The login is the slice plan's, read by visual-measure.sh (the one reading of the grammar) — never the caller's.
plans=()
for p in "$PROJECT/.claude/plans/$SLICE"-*.md; do [[ -f "$p" ]] && plans+=("$p"); done
[[ ${#plans[@]} -eq 1 ]] || refuse "slice_plan:${#plans[@]}_plans_for_$SLICE"
lg="$(bash "$SCRIPT_DIR/visual-measure.sh" --login --project "$PROJECT" "${plans[0]}" 2>/dev/null)"
login=() save_cmd="" form_login=""
case "$(sed -n 's/^LOGIN=//p' <<< "$lg" | head -n 1)" in
  none) ;;
  form) form_login=1 ;;
  restore)
    key="$(sed -n 's/^LOGIN_KEY=//p' <<< "$lg" | head -n 1)"; check="$(sed -n 's/^LOGIN_CHECK=//p' <<< "$lg" | head -n 1)"
    value="$(sed -n 's/^LOGIN_VALUE=//p' <<< "$lg" | head -n 1)"; save_cmd="$(sed -n 's/^SAVE_CMD=//p' <<< "$lg" | head -n 1)"
    [[ -n "$key" && "$check" =~ ^(text|url)$ && -n "$value" ]] || refuse "login:unreadable"
    login=(--restore "$key" --restore-save never "--restore-check-$check" "$value") ;;
  *) refuse "login:$(sed -n 's/^REASON=//p' <<< "$lg" | head -n 1)" ;;
esac
full=(agent-browser --config "$CONFIG" --action-policy "$POLICY" --session "$SESSION" "${window[@]}" "${login[@]}" "$cmd" "$@")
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

# A form login (slice-121): scripts/visual-form-login.sh logs the session in before its first call, and answers at once
# when it is logged in already. A login that is not ok holds the call back, like a session that was not restored.
if [[ -n "$form_login" && "$cmd" != close ]]; then
  fl="$(env "${unset_args[@]}" bash "$SCRIPT_DIR/visual-form-login.sh" --project "$PROJECT" "${plans[0]}" -- \
    --config "$CONFIG" --action-policy "$POLICY" --session "$SESSION" "${window[@]}" </dev/null 2>/dev/null)"
  if ! grep -qx 'LOGIN=ok' <<< "$fl"; then
    state="$(sed -n 's/^LOGIN=//p' <<< "$fl" | head -n 1)"
    echo "SESSION=login-${state:-failed}:$(sed -n 's/^REASON=//p' <<< "$fl" | head -n 1)" >&2
    exit 5
  fi
else
  form_login=""
fi
[[ ${#login[@]} -eq 0 && -z "$form_login" ]] && exec env "${unset_args[@]}" "${full[@]}"

# With a login: the output reaches the caller only when agent-browser restored the session with its marker.
errf="$(mktemp)"; trap 'rm -f "$errf"' EXIT
out="$(env "${unset_args[@]}" "${full[@]}" 2>"$errf")"; rc=$?
if [[ -n "$form_login" ]]; then
  # a browser that restarted under a running session is logged out: its page is held back too (review R1-2)
  if grep -q '^\[agent-browser\].*launched browser' "$errf"; then
    env "${unset_args[@]}" agent-browser --config "$CONFIG" --action-policy "$POLICY" --session "$SESSION" "${window[@]}" close >/dev/null 2>&1
    echo "SESSION=login-lost:browser_restarted" >&2
    exit 5
  fi
  [[ -n "$out" ]] && printf '%s\n' "$out"
  cat "$errf" >&2
  exit "$rc"
fi
status="$(sed -n 's/^\[agent-browser\].*restore: \([a-z_]*\).*/\1/p' "$errf" | tail -n 1)"
if [[ "$status" != loaded && "$cmd" != close ]]; then   # closing shows no page: its own exit status counts
  case "$status" in loaded_but_invalid) echo "SESSION=expired:$key" >&2 ;; missing) echo "SESSION=missing:$key" >&2 ;;
    *) echo "SESSION=not-restored:${status:-none}" >&2 ;; esac
  echo "SAVE_CMD=$save_cmd" >&2
  exit 5
fi
[[ -n "$out" ]] && printf '%s\n' "$out"
cat "$errf" >&2
exit "$rc"
