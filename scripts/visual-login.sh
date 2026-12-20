#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# visual-login.sh — the human saves the visual check's login once (D44 → Login, epic-009 entry `ui-checker-login`,
# slice-115).
#
# WHY ------------------------------------------------------------------------
# The browser check measures and judges pages behind a login. No agent reads or types a real password (D44), so the
# human logs in once, in a visible browser, and agent-browser keeps the session under a key outside the project
# (~/.agent-browser/sessions/). The check restores it through the key and never writes it. What must never happen:
# a logged-out state saved over the human's session — agent-browser's `--restore-save auto` does exactly that when no
# state exists yet (probed on 0.41.0), and its marker check runs only at launch. So this helper saves only after it
# has seen the logged-in marker itself, and closes without saving on anything else.
#
# WHAT -----------------------------------------------------------------------
#   visual-login.sh save  --project <root> <key> <url> (--check-text <text> | --check-url <glob>) [--timeout <s>]
#       first proves that the marker tells logged-in from logged-out (review R1-4): <url> in a headless session of its
#       own with no saved state (craft-lp-<pid>) must not show it within 3 s — else REFUSED=marker_shown_logged_out,
#       exit 4, nothing written: a marker the login page shows too would save that page over the human's session.
#       Then it opens <url> in a VISIBLE browser (session craft-login-<key>, --restore <key>, so a saved session that is still
#       valid is simply confirmed) with `--restore-save never` — nothing is written while the human logs in —, waits
#       up to <s> seconds (default 300) until the page shows <text> (`wait --text`) or its URL matches <glob>
#       (`wait --url`), then closes with `--restore <key> --restore-save always`: the one save. On a timeout or an
#       error it closes with `--restore-save never`: nothing is written, an earlier session stays as it was. After a
#       save it verifies the session headless, as the check will restore it; a save it cannot confirm there has
#       still replaced the earlier session (saved-unverified).
#   visual-login.sh check --project <root> <key> <url> (--check-text <text> | --check-url <glob>)
#       restores <key> headless in a session of its own, saves nothing, and reports whether the marker holds.
#
# Output (key=value lines, exit 0 whenever RESULT= is printed):
#   save:   RESULT=saved | saved-unverified | not-saved   REASON=<why> (not-saved: timeout_<s>s, browser_error,
#           probe_error, close_failed — an earlier session stays as it was; saved-unverified: verify_<status> — the
#           earlier session WAS replaced, the headless restore did not confirm the new one)
#           [ERROR=<agent-browser's first `✗` line, e.g. an action its policy denied>]
#   check:  RESULT=valid | expired | missing | not-restored   STATUS=<agent-browser's restoreStatus|none>
#           [ERROR=<agent-browser's error, e.g. a session socket path past 103 bytes — a long $HOME>]
#   both:   ENCRYPTED=yes|no — no: AGENT_BROWSER_ENCRYPTION_KEY is not set, so the session lies unencrypted in
#           ~/.agent-browser/sessions/ (D44's residual risk, printed as a ⚠ line too). The check needs the same key
#           in its environment as the save.
# Nothing here prints cookies, storage or a saved state — the policy `scripts/visual-browser.sh --action-policy
# <root> login` (open, wait, close) is passed on every call — and no AGENT_BROWSER_* session setting of the
# human's environment applies (`visual-browser.sh --dropped-env`; the neutral `--config` of `--neutral-config`, here
# in a temp directory, so nothing is written into the project). `agent-browser open <url>` is judged against the
# user's deny / ask rules first (scripts/permission-rule-match.sh): a rule on agent-browser is never gone around
# (D34). Exit 2: usage; 4: refused (REFUSED=<why>, nothing written).
#
# Test-only: CRAFT_TEST_VISUAL_LOGIN_HEADLESS=1 drops --headed (the harness logs in through a URL that sets the
# cookie itself).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BROWSER="$SCRIPT_DIR/visual-browser.sh"
MATCHER="$SCRIPT_DIR/permission-rule-match.sh"

usage() { echo "usage: visual-login.sh save|check --project <root> <key> <url> (--check-text <text> | --check-url <glob>) [--timeout <s>]" >&2; exit 2; }
refuse() { echo "REFUSED=$1"; exit 4; }

MODE="${1:-}"; shift || true
[[ "$MODE" == save || "$MODE" == check ]] || usage
PROJECT="" KEY="" URL="" CHECK="" VALUE="" TIMEOUT=300
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) PROJECT="${2:-}"; shift 2 ;;
    --check-text) CHECK=text; VALUE="${2:-}"; shift 2 ;;
    --check-url) CHECK=url; VALUE="${2:-}"; shift 2 ;;
    --timeout) TIMEOUT="${2:-}"; shift 2 ;;
    -*) usage ;;
    *) if [[ -z "$KEY" ]]; then KEY="$1"; elif [[ -z "$URL" ]]; then URL="$1"; else usage; fi; shift ;;
  esac
done
[[ -n "$PROJECT" && -d "$PROJECT" && -n "$KEY" && -n "$URL" && -n "$CHECK" && -n "$VALUE" ]] || usage
# at most 32 characters: agent-browser's socket ~/.agent-browser/<session>.sock may not pass 103 bytes
[[ "$KEY" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,31}$ ]] || refuse "key:$KEY"
[[ "$URL" =~ ^https?:// ]] || refuse "url_scheme"
[[ "$TIMEOUT" =~ ^[1-9][0-9]*$ ]] || usage
PROJECT="$(cd "$PROJECT" && pwd -P)"
command -v agent-browser >/dev/null 2>&1 || refuse "agent_browser_missing"

# The user's rules judge the browser call this helper makes, as a rule names it (D34). Doubt refuses.
printf -v shown '%q ' agent-browser open "$URL"
m="$(bash "$MATCHER" --project "$PROJECT" --command "${shown% }" 2>/dev/null)"
grep -qx 'MATCH=no' <<< "$m" || refuse "rule:$(sed -n 's/^RULE=//p;s/^REASON=//p' <<< "$m" | head -n 1)"

# Nothing is written into the project: the neutral config and the policy live in a temp root of their own.
TMPROOT="$(mktemp -d)"
trap 'rm -rf "$TMPROOT"' EXIT
mkdir -p "$TMPROOT/.craft/visual"
CONFIG="$(bash "$BROWSER" --neutral-config "$TMPROOT")" || refuse "no_neutral_config"
POLICY="$(bash "$BROWSER" --action-policy "$TMPROOT" login)" || refuse "no_action_policy"
dropped="$(bash "$BROWSER" --dropped-env)"
[[ -n "$dropped" ]] || refuse "dropped_env_unavailable"
unset_args=()
while IFS= read -r v; do [[ -n "$v" ]] && unset_args+=(-u "$v"); done <<< "$dropped"

ab() { # ab <session> <extra global flags…> -- <command> [args…] — stdout to the caller, stderr to $TMPROOT/err
  local session="$1"; shift
  local g=()
  while [[ $# -gt 0 && "$1" != -- ]]; do g+=("$1"); shift; done
  shift
  (cd "$TMPROOT" && env "${unset_args[@]}" agent-browser --config "$CONFIG" --action-policy "$POLICY" \
    --session "$session" "${g[@]}" "$@" 2>>"$TMPROOT/err")
}

encrypted() {
  if [[ -n "${AGENT_BROWSER_ENCRYPTION_KEY:-}" ]]; then echo "ENCRYPTED=yes"; else
    echo "ENCRYPTED=no"
    echo "⚠ AGENT_BROWSER_ENCRYPTION_KEY is not set: the session lies unencrypted in ~/.agent-browser/sessions/. Set a 64-hex key (openssl rand -hex 32) in your shell profile — the check needs the same key."
  fi
}

# check: restore headless, save nothing, read agent-browser's restoreStatus — a failed marker check is exit 0 with
# the page opened anyway, so the status is the only answer (probed on 0.41.0). Prints the status, `none` without one.
restore_status() {
  local session="craft-lc-$$" out   # short: the socket path limit
  out="$(ab "$session" --restore "$KEY" --restore-save never "--restore-check-$CHECK" "$VALUE" --json -- open "$URL")"
  ab "$session" --restore-save never -- close >/dev/null
  # the status, then agent-browser's own error (a socket path too long, a browser that would not start) if any
  python3 -c 'import json,sys
for line in reversed(sys.stdin.read().strip().splitlines()):
    try: j = json.loads(line)
    except ValueError: continue
    print(((j.get("data") or {}).get("lifecycle") or {}).get("restoreStatus") or "none")
    if j.get("error"): print(" ".join(str(j["error"]).split())[:200])
    break
else: print("none")' <<< "$out" 2>/dev/null || echo none
}

if [[ "$MODE" == check ]]; then
  rs="$(restore_status)"; st="$(head -n 1 <<< "$rs")"; er="$(sed -n 2p <<< "$rs")"
  case "$st" in loaded) r=valid ;; loaded_but_invalid) r=expired ;; missing) r=missing ;; *) r=not-restored ;; esac
  echo "RESULT=$r"; echo "STATUS=$st"; [[ -n "$er" ]] && echo "ERROR=$er"; encrypted
  exit 0
fi

# save: visible browser, the human logs in, the marker seen → close and save; anything else → close, save nothing.
SESSION="craft-login-$KEY"
headed=(--headed); [[ -n "${CRAFT_TEST_VISUAL_LOGIN_HEADLESS:-}" ]] && headed=()
# Launched with --restore-save never: under `always` agent-browser autosaves at once and periodically, so a logged-out
# state would land over the human's session while they log in (probed on 0.41.0). The one save is the close's: a
# close overrides the save policy only when it names the key too.
# agent-browser's own error line (`✗ …`, the first one) — a browser that does not start must say why. It names an
# action or a URL, never a session value: the human's state is never printed by agent-browser's errors.
ab_error() { sed -n 's/^✗ *//p' "$TMPROOT/err" 2>/dev/null | head -n 1 | cut -c1-240; }
not_saved() {
  local e; e="$(ab_error)"
  ab "$SESSION" --restore "$KEY" --restore-save never -- close >/dev/null
  echo "RESULT=not-saved"; echo "REASON=$1"; [[ -n "$e" ]] && echo "ERROR=$e"; encrypted; exit 0
}
# The marker must tell logged-in from logged-out (review R1-4): a session of its own with no saved state must not show
# it, or the wait below would pass on the login page and the close would save that page over the human's session. Only
# agent-browser's own timeout means "not shown"; any other failure is doubt. The 3 s timeout is set on every call of
# the session: it is part of the launch, and a call with another value relaunches the browser on a blank page (0.41.0).
pab() { AGENT_BROWSER_DEFAULT_TIMEOUT=3000 ab "$@"; }
PROBE="craft-lp-$$"
if ! pab "$PROBE" -- open "$URL" >/dev/null; then pab "$PROBE" -- close >/dev/null; not_saved probe_error; fi
: > "$TMPROOT/err"
if [[ "$CHECK" == text ]]; then pab "$PROBE" -- wait --text "$VALUE" >/dev/null; else pab "$PROBE" -- wait --url "$VALUE" >/dev/null; fi
shown=$?
pab "$PROBE" -- close >/dev/null
if [[ $shown -eq 0 ]]; then refuse "marker_shown_logged_out"; fi
grep -q 'timed out' "$TMPROOT/err" || not_saved probe_error
: > "$TMPROOT/err"
ab "$SESSION" "${headed[@]}" --restore "$KEY" --restore-save never -- open "$URL" >/dev/null || not_saved browser_error
echo "A browser window shows $URL — log in there. Waiting up to ${TIMEOUT}s for the logged-in marker ($CHECK: $VALUE)." >&2
deadline=$((SECONDS + TIMEOUT)) seen=no
while [[ $SECONDS -lt $deadline ]]; do
  if [[ "$CHECK" == text ]]; then ab "$SESSION" -- wait --text "$VALUE" >/dev/null && { seen=yes; break; }
  else ab "$SESSION" -- wait --url "$VALUE" >/dev/null && { seen=yes; break; }; fi
  sleep 1
done
[[ "$seen" == yes ]] || not_saved "timeout_${TIMEOUT}s"
: > "$TMPROOT/err"
ab "$SESSION" --restore "$KEY" --restore-save always -- close >/dev/null || not_saved close_failed
grep -q 'save: saved' "$TMPROOT/err" || { echo "RESULT=not-saved"; echo "REASON=close_failed"; encrypted; exit 0; }
rs="$(restore_status)"; st="$(head -n 1 <<< "$rs")"
[[ "$st" == loaded ]] || { echo "RESULT=saved-unverified"; echo "REASON=verify_$st"; sed -n '2s/^/ERROR=/p' <<< "$rs"; encrypted; exit 0; }
echo "RESULT=saved"; encrypted
exit 0
