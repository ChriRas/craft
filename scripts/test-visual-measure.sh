#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# test-visual-measure.sh — self-contained tests for scripts/visual-measure.sh, the measurable half of the
# per-slice browser check (D44, epic-009 entry `visual-measure`): parse a slice plan's <!-- craft:visual -->
# block, judge its server command against the user's rules, drive agent-browser per page x width x mode,
# measure horizontal overflow, take screenshots into a self-ignored .craft/visual/<slice-id>/ and append
# the evidence round under the plan's ## Visual Evidence.
#
# The case table below was written before the helper existed; it is the contract the helper is judged by.
#
#   none / malformed      no block, a block in a fence, a malformed line, two markers → none / cannot-run, nothing ran
#   pass / counts         one page, default mode: 4 measurements and 4 screenshots; two pages x two modes: 16
#   fail                  page wider than the viewport (only at the narrow widths); a container overflowing
#                         (every width, naming the container and its widest child); intended scroll is no finding
#   cannot-run            agent-browser missing / too old (check-toolchain.sh's verdict), python3 missing,
#                         a page unreachable, a redirect away from the page, viewport or mode not applied,
#                         a server never ready (its process group killed), a server command refused by a rule
#   login                 `login :: restore <key> check-text "<t>" | check-url <g>` (slice-115) puts --restore <key>
#                         --restore-save never --restore-check-… on every browser call; a login line without a marker,
#                         check-fn, an unquoted text or a key past 32 characters is malformed; only restoreStatus `loaded`
#                         goes on — loaded_but_invalid / missing / another / none → cannot-run session_* with SAVE_CMD=,
#                         nothing measured; no cookies / storage / state command is ever issued
#   policy                every call carries visual-browser.sh's measure policy (default deny, its own actions, no
#                         cookies / storage / state); no policy → cannot-run; --login parses only (no side effect)
#   visual-login.sh       save launches with --restore-save never and saves once, at the close naming the key, only
#                         after the marker; a timeout or an unconfirmed save writes nothing; check maps every status;
#                         rules, the key limit, isolation, nothing written into the project
#   form login            `login :: form …` (slice-121): scripts/visual-form-login.sh logs in with the tracked seed's account
#                         before the first page — the order of the calls, one policy (measure-form) and session on all
#                         of them; every refusal (untracked / missing / outside / secret seed, a value not in it word for
#                         word, a host not local, before or after a redirect, a marker the login page shows, a rule) with
#                         nothing typed; every failure closes the session; the password in no output, no evidence, no
#                         --login; a restarted browser → login_lost; a leftover checker session closed; malformed
#                         lines; mutated helper copies go red. For real: pass with nothing saved, pass again after every
#                         session expired, a wrong password → cannot-run
#   design                `design :: <ref>` (slice-114): a path inside the project or an http(s) URL, printed as
#                         DESIGN=, never measured or opened; outside / missing / secret / another scheme / twice /
#                         outside the block → cannot-run, nothing ran
#   isolation             agent-browser runs with its working directory in .craft/visual/<slice-id>/ (a project's
#                         ./agent-browser.json is not picked up)
#   evidence              rounds append (Run 1 stays byte-identical), the section is created after
#                         ## Verification Evidence when missing, .craft/visual/ ignores itself (git status clean,
#                         tree-dirt-state.sh DIRTY=no)
#   server                a real `python3 -m http.server` started from the block, ready, measured, stopped
#   --serve               (slice-116) start / stop the block's server for the ui-checker, a real http.server: started and
#                         left running (the caller's pipe not held), state in server.json, start twice refused, stop
#                         ends the whole group, stop twice → none; a deny / ask rule (also through `exec`), a port in
#                         use, never ready → cannot-run with nothing left running; a reused number never signalled; an
#                         unreadable state file, no block / no server line / malformed; the plan never written
#   usage                 missing plan → exit 2, plan not found → exit 3
#   real browser          a local fixture measured by the real agent-browser: a too-wide table reads fail and
#                         names it, a clean page passes; agent-browser not usable → a visible SKIP line. The login
#                         (slice-115) for real: a cookie-login server, visual-login.sh save → measured (pass) and seen by
#                         the wrapper; the session expired at the same URL → cannot-run session_expired, the wrapper
#                         holds the page back; a save without the marker leaves the session as it was — in a short
#                         HOME of its own under /tmp (removed on exit), never the human's ~/.agent-browser
#
# Stub cases point $HOME and the managed-settings directory at fixtures and put a stub `agent-browser` first
# on PATH (it logs every call with its working directory). Run it directly:
#
#   bash scripts/test-visual-measure.sh
#
# It writes nothing outside its own mktemp directories (removed on exit).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HELPER="$SCRIPT_DIR/visual-measure.sh"
TREE_DIRT="$SCRIPT_DIR/tree-dirt-state.sh"
[[ -f "$HELPER" ]] || { echo "FATAL: scripts/visual-measure.sh not found next to this harness" >&2; exit 2; }

PASS=0
FAIL=0
ok()  { printf '  PASS  %s\n' "$1"; PASS=$((PASS + 1)); }
# FAILED_CASES is printed again right before RESULT: verify-run.sh keeps only an output's last lines as evidence, and a
# red case far up the output was invisible there (slice-114: two verify rounds red, the case unknown, never reproduced).
FAILED_CASES=""
bad() { printf '  FAIL  %s\n' "$1"; FAIL=$((FAIL + 1)); local first="${1%%$'\n'*}"; FAILED_CASES="${FAILED_CASES:+$FAILED_CASES | }${first:0:120}"; }
has() { grep -qF -- "$2" <<< "$1"; }
field() { sed -n "s/^$2=//p" <<< "$1" | head -n 1; }

ROOT="$(mktemp -d)"
cleanup() {
  # a server a failing case left behind must not outlive the harness
  [[ -f "$ROOT/srv.pid" ]] && kill "$(cat "$ROOT/srv.pid")" 2>/dev/null
  [[ -f "$ROOT/login-srv.pid" ]] && kill "$(cat "$ROOT/login-srv.pid")" 2>/dev/null
  [[ -n "${LH:-}" && -d "$LH" ]] && rm -rf "$LH"
  rm -rf "$ROOT"
}
trap cleanup EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_CEILING_DIRECTORIES="$ROOT"
unset CLAUDE_CONFIG_DIR
REAL_PATH="$PATH"

# --- the agent-browser stub ------------------------------------------------------------------
STUB_BIN="$ROOT/stub-bin"
mkdir -p "$STUB_BIN"
cat > "$STUB_BIN/agent-browser" <<'STUB'
#!/usr/bin/env bash
D="${STUB_DIR:?}"
flat="$*"; printf '%s\t%s\n' "$PWD" "${flat//$'\n'/ }" >> "$D/calls.log"   # one line per call (the eval script is multi-line)
[[ -n "${AGENT_BROWSER_RESTORE:-}${AGENT_BROWSER_SESSION_NAME:-}${AGENT_BROWSER_AUTO_CONNECT:-}${AGENT_BROWSER_CDP:-}${AGENT_BROWSER_CONFIG:-}${AGENT_BROWSER_NAMESPACE:-}" ]] && echo leak >> "$D/env-leak"
if [[ "${1:-}" == "--version" ]]; then echo "agent-browser ${STUB_VERSION:-0.41.0}"; exit 0; fi
args=() restore="" rsave="" launchopt="" pol="" sess=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --config) [[ "$(cat "${2:-/nonexistent}" 2>/dev/null)" == "{}" ]] || echo "${2:-none}" >> "$D/config-bad"; shift 2 ;;
    --action-policy)
      # a policy agent-browser 0.41.0 would load: default deny and an allowlist; anything else is logged as bad
      python3 -c 'import json,sys; p=json.load(open(sys.argv[1])); sys.exit(0 if p.get("default")=="deny" and isinstance(p.get("allow"),list) else 1)' "${2:-/nonexistent}" 2>/dev/null \
        || echo "${2:-none}" >> "$D/policy-bad"
      cp "${2:-/nonexistent}" "$D/policy-last" 2>/dev/null; pol="${2:-}"; shift 2 ;;
    --restore) restore="$2"; shift 2 ;;
    --restore-save) rsave="$2"; shift 2 ;;
    --session) sess="$2"; shift 2 ;;
    --restore-check-text|--restore-check-url) shift 2 ;;
    --json) shift ;;
    --headed|--allow-file-access) launchopt=1; shift ;;
    *) args+=("$1"); shift ;;
  esac
done
# 0.41.0: a launch option makes the launch an explicit `launch` action, which the policy judges (slice-115 Phase 5)
if [[ -n "$launchopt" && -n "$pol" && ! -f "$D/launched" ]]; then
  python3 -c 'import json,sys; sys.exit(0 if "launch" in json.load(open(sys.argv[1])).get("allow", []) else 1)' "$pol" 2>/dev/null \
    || { echo "✗ Action 'launch' denied by policy: Action 'launch' is not in the allow list" >&2; exit 1; }
  : > "$D/launched"
fi
# with --restore, agent-browser reports the restore on stderr every call (STUB_RESTORE_STATUS, default loaded)
st="${STUB_RESTORE_STATUS:-loaded}"
[[ -n "$restore" && "$st" != none ]] && echo "[agent-browser] restore: $st" >&2
okj() { echo '{"success":true,"data":{},"error":null}'; }
[[ "$sess" == craft-lp-* ]] && echo "${args[0]:-} ${AGENT_BROWSER_DEFAULT_TIMEOUT:-unset}" >> "$D/probe-timeout"   # one launch setting per session
case "${args[0]:-}" in
  open)
    if [[ -f "$D/unreachable" ]] && grep -qxF -- "${args[1]}" "$D/unreachable"; then
      echo '{"success":false,"data":null,"error":"net::ERR_CONNECTION_REFUSED"}'; exit 1
    fi
    [[ "$rsave" == always ]] && echo "${args[1]}" >> "$D/launch-always"   # a save policy that writes while waiting
    printf '%s' "${args[1]}" > "$D/cur"
    if [[ -n "${STUB_RELAUNCH:-}" && "${args[1]}" == "$STUB_RELAUNCH" ]]; then echo '{"success":true,"data":{"lifecycle":{"launched":true}},"error":null}'; exit 0; fi
    if [[ -n "$restore" && "$st" != none ]]; then
      printf '{"success":true,"data":{"lifecycle":{"restoreStatus":"%s","saveStatus":"not_attempted"}},"error":null}\n' "$st"
    else okj; fi ;;
  wait)
    if [[ "${args[1]:-}" == --text || "${args[1]:-}" == --url ]] && [[ "$sess" == craft-visual-* ]]; then   # the form login
      if [[ -n "${STUB_FIRST_LOGGED_OUT:-}" && "$(cat "$D/cur")" != */login ]]; then :
      elif [[ -f "$D/submitted" ]]; then [[ -z "${STUB_NO_MARKER:-}" ]] && { okj; exit 0; }
      else [[ -n "${STUB_MARKER_LOGGED_OUT:-}" ]] && { okj; exit 0; }; fi
      echo '{"success":false,"data":null,"error":"Wait timed out"}'; exit 1
    fi
    if [[ "${args[1]:-}" == --text || "${args[1]:-}" == --url ]]; then   # visual-login.sh waiting for the marker
      if [[ "$sess" == craft-lp-* ]]; then   # its logged-out probe: a session with no saved state
        [[ -n "${STUB_MARKER_LOGGED_OUT:-}" ]] && { okj; exit 0; }
        [[ -n "${STUB_PROBE_ERROR:-}" ]] && { echo "✗ Browser crashed" >&2; exit 1; }
        echo "✗ Wait timed out after ${AGENT_BROWSER_DEFAULT_TIMEOUT:-25000}ms" >&2; exit 1
      fi
      [[ -n "${STUB_LOGIN_SEEN:-}" ]] && { okj; exit 0; }
      echo '{"success":false,"data":null,"error":"Timeout 25000ms exceeded"}'; exit 1
    fi
    if [[ -n "${STUB_NO_IDLE:-}" ]]; then echo '{"success":false,"data":null,"error":"Timeout 25000ms exceeded"}'; exit 1; fi
    okj ;;
  set)
    case "${args[1]:-}" in
      viewport) w="${args[2]}"; [[ -n "${STUB_BAD_VIEWPORT:-}" ]] && w=$((w - 100)); printf '%s' "$w" > "$D/vw" ;;
      media) printf '%s' "${args[2]}" > "$D/media" ;;
    esac
    okj ;;
  eval)
    python3 - "$D" <<'PY'
import json, os, sys
d = sys.argv[1]
rd = lambda n, dflt: open(os.path.join(d, n)).read() if os.path.exists(os.path.join(d, n)) else dflt
url = rd("cur", "")
vw = int(rd("vw", "1280"))
media = rd("media", "light")
cfg = json.load(open(os.path.join(d, "pages.json"))).get(url, {})
dark = media == "dark" and not os.environ.get("STUB_NO_MEDIA")
n = int(rd("evals", "0")) + 1
open(os.path.join(d, "evals"), "w").write(str(n))
jitter = n if os.environ.get("STUB_UNSTABLE") else 0   # a page that never holds still
res = {"status": cfg.get("status", 0), "href": cfg.get("redirect") or url, "innerWidth": vw, "dark": dark,
       "page": {"sw": max(vw, cfg.get("page_min", 0)) + jitter, "cw": vw}, "offenders": cfg.get("offenders", [])}
print(json.dumps({"success": True, "data": {"result": res}, "error": None}))
PY
    ;;
  screenshot) [[ -z "${STUB_NO_SHOT:-}" ]] && printf 'PNG' > "${args[1]}"; okj ;;
  close)
    if [[ -n "$restore" && "$rsave" == always ]]; then echo "$restore" >> "$D/saved"; echo "[agent-browser] save: saved" >&2; fi
    okj ;;
  fill|press|click)
    if [[ -n "${STUB_FAIL_AT:-}" && "${args[*]}" == *"$STUB_FAIL_AT"* ]]; then
      printf '{"success":false,"data":null,"error":"Element not found, tried %s"}\n' "${args[2]:-}"; exit 1
    fi
    [[ "${args[0]}" == fill ]] || : > "$D/submitted"
    okj ;;
  get) [[ -n "${STUB_LANDED_LATE:-}" ]] && grep -q -- ' fill ' "$D/calls.log" && STUB_LANDED="$STUB_LANDED_LATE"
    printf '{"success":true,"data":{"url":"%s"},"error":null}\n' "${STUB_LANDED:-$(cat "$D/cur")}" ;;
  session) printf '{"success":true,"data":{"sessions":[%s]},"error":null}\n' "${STUB_SESSIONS:-}" ;;
  *) echo '{"success":false,"data":null,"error":"stub: unknown command"}'; exit 1 ;;
esac
STUB
chmod +x "$STUB_BIN/agent-browser"

# --- fixtures --------------------------------------------------------------------------------
new_fixture() { # → a fixture dir: home/, managed/, proj/ (a git repo), stub/ (stub state); no rule anywhere
  local d
  d="$(mktemp -d "$ROOT/fx.XXXXXX")"
  mkdir -p "$d/home/.claude" "$d/managed" "$d/proj/.claude/plans" "$d/stub"
  git -C "$d/proj" init -q
  : > "$d/stub/calls.log"
  printf '{}\n' > "$d/stub/pages.json"
  printf '%s' "$d"
}
pages() { printf '%s\n' "$2" > "$1/stub/pages.json"; }
deny_rule() { printf '{ "permissions": { "deny": [ "%s" ] } }\n' "$2" > "$1/home/.claude/settings.json"; }
ask_rule()  { printf '{ "permissions": { "ask": [ "%s" ] } }\n' "$2" > "$1/home/.claude/settings.json"; }
free_port() { python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1]);s.close()'; }
answers_http() { python3 -c 'import sys,urllib.request;urllib.request.urlopen(sys.argv[1],timeout=2)' "$1" 2>/dev/null; }

# write_plan <fixture> <test-strategy body> [with-verification-evidence: yes|no]
write_plan() {
  local f="$1" body="$2" ve="${3:-yes}"
  {
    printf '# Slice 900 — fixture\n\n> Status: testing\n> Slice-ID: slice-900\n\n## Goal\n\nA fixture.\n\n'
    printf '## Test Strategy\n\n%s\n\n## Sub-Tasks\n\n- [x] one\n\n' "$body"
    [[ "$ve" == yes ]] && printf '## Verification Evidence\n\n(none yet)\n\n'
    printf '## Recap Draft\n\n(not yet recorded)\n'
  } > "$f/proj/.claude/plans/slice-900-fixture.md"
}
PLAN_REL=".claude/plans/slice-900-fixture.md"

run() { # run <fixture> [env assignments…] — the helper with the stub first on PATH
  local f="$1"; shift
  env HOME="$f/home" CRAFT_TEST_MANAGED_DIR="$f/managed" STUB_DIR="$f/stub" PATH="$STUB_BIN:$REAL_PATH" \
    CRAFT_TEST_VISUAL_READY_TIMEOUT="${READY_TIMEOUT:-5}" "$@" \
    bash "$HELPER" --project "$f/proj" "$PLAN_REL" 2>&1
}
calls() { cat "$1/stub/calls.log"; }
browser_calls() { grep -v -- '--version' "$1/stub/calls.log"; }  # the version probe is no browser action
plan_text() { cat "$1/proj/$PLAN_REL"; }

U1="http://127.0.0.1:9/list"
U2="http://127.0.0.1:9/detail"
# A page served nowhere is reachable for the stub only when the helper does not probe it itself; the stub
# cases therefore use file:// pages the fixture creates, so the helper's own reachability probe passes.
mkpage() { mkdir -p "$1/proj/site"; printf '<html><body>%s</body></html>\n' "$2" > "$1/proj/site/$2.html"; printf 'file://%s/proj/site/%s.html' "$(cd "$1" && pwd -P)" "$2"; }

echo "== none / malformed: nothing runs"
F="$(new_fixture)"; write_plan "$F" "No visual block here."
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == none ]] && ok "no block → RESULT=none" || bad "no block → RESULT=none (got: $out)"
[[ -z "$(browser_calls "$F")" ]] && ok "no block → no browser action" || bad "no block drove the browser"
has "$(plan_text "$F")" "## Visual Evidence" && ok "no block → a round is still written" || bad "no block wrote no round"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '```\n<!-- craft:visual -->\n- page list :: %s\n```' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == none ]] && ok "block inside a fence → none (an example)" || bad "fenced block → none (got: $out)"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- pages :: nonsense' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "malformed" \
  && ok "malformed line → cannot-run, REASON=malformed:…" || bad "malformed line (got: $out)"
[[ -z "$(browser_calls "$F")" ]] && ok "malformed → no browser action" || bad "malformed drove the browser"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n\n<!-- craft:visual -->\n- page list :: %s' "$P" "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$out" "markers" && ok "two markers → cannot-run" || bad "two markers (got: $out)"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n\n- modes :: dark' "$P")"
out="$(run "$F")"
has "$(field "$out" REASON)" "visual_line_outside_block" && [[ -z "$(browser_calls "$F")" ]] \
  && ok "a modes line below a blank line (outside the block) → malformed, nothing ran" || bad "line outside block (got: $out)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- page list :: %s' "$P" "$P")"
out="$(run "$F")"
has "$(field "$out" REASON)" "duplicate_page_list" && ok "duplicate page name → malformed" || bad "duplicate page (got: $out)"
F="$(new_fixture)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: ftp://example.org/x')"
out="$(run "$F")"
has "$(field "$out" REASON)" "url_scheme" && ok "a page URL that is not http(s) or file → malformed" || bad "url scheme (got: $out)"

echo "== pass / counts"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == pass && "$(field "$out" MEASURED)" == 4 && "$(field "$out" FINDINGS)" == 0 ]] \
  && ok "one page, default light → pass, MEASURED=4" || bad "one page pass (got: $out)"
n=0; for w in 768 1024 1280 1920; do [[ -f "$F/proj/.craft/visual/slice-900/run-1/list-$w-light.png" ]] && n=$((n + 1)); done
[[ $n -eq 4 ]] && ok "four screenshots under .craft/visual/slice-900/run-1/" || bad "screenshots: $n of 4"
has "$(plan_text "$F")" "### Run 1 — " && has "$(plan_text "$F")" "- result · pass" \
  && ok "round 1 with a pass result line" || bad "round 1 text"

F="$(new_fixture)"; P="$(mkpage "$F" list)"; Q="$(mkpage "$F" detail)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- page detail :: %s\n- modes :: light, dark' "$P" "$Q")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == pass && "$(field "$out" MEASURED)" == 16 ]] && ok "two pages x two modes → MEASURED=16" || bad "16 measurements (got: $out)"
[[ -f "$F/proj/.craft/visual/slice-900/run-1/detail-1920-dark.png" ]] && ok "dark screenshot named <page>-<width>-dark" || bad "dark screenshot missing"

echo "== fail"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
pages "$F" "{\"$P\": {\"page_min\": 1100}}"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == fail && "$(field "$out" FINDINGS)" == 2 ]] && ok "page wider than viewport → fail at two widths" || bad "page overflow (got: $out)"
has "$(field "$out" FAILED)" "list@768/light" && has "$(field "$out" FAILED)" "list@1024/light" \
  && ! has "$(field "$out" FAILED)" "list@1280" && ok "FAILED names 768 and 1024, not 1280" || bad "FAILED list: $(field "$out" FAILED)"
has "$(plan_text "$F")" "page 1100 px > viewport 768 px" && ok "evidence states the page overflow" || bad "page overflow text"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
pages "$F" "{\"$P\": {\"offenders\": [{\"sel\": \"div.box\", \"over\": 300, \"widest\": \"div.box > table.too-wide\"}]}}"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == fail && "$(field "$out" FINDINGS)" == 4 ]] && ok "container overflow → fail at every width" || bad "container overflow (got: $out)"
has "$(plan_text "$F")" "div.box +300 px (widest: div.box > table.too-wide)" && ok "evidence names the container and its widest child" || bad "container text"

echo "== cannot-run"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
NOAB="$ROOT/noab-bin"; mkdir -p "$NOAB"
for t in bash python3 git sed awk grep cat mktemp dirname basename head tail tr sort uname env date mkdir rm mv cp chmod ln readlink printf; do
  p="$(PATH="$REAL_PATH" command -v "$t" 2>/dev/null)" && ln -sf "$p" "$NOAB/$t"
done
out="$(env HOME="$F/home" CRAFT_TEST_MANAGED_DIR="$F/managed" STUB_DIR="$F/stub" PATH="$NOAB" bash "$HELPER" --project "$F/proj" "$PLAN_REL" 2>&1)"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == agent_browser_missing ]] \
  && ok "agent-browser missing → cannot-run" || bad "agent-browser missing (got: $out)"

out="$(run "$F" STUB_VERSION=0.37.0)"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "agent_browser_too_old" \
  && ok "agent-browser 0.37.0 → cannot-run (too old, check-toolchain.sh's minimum)" || bad "too old (got: $out)"

NOPY="$ROOT/nopy-bin"; mkdir -p "$NOPY"
for t in bash git sed awk grep cat mktemp dirname basename head tail tr sort uname env date mkdir rm mv cp chmod ln readlink printf; do
  p="$(PATH="$REAL_PATH" command -v "$t" 2>/dev/null)" && ln -sf "$p" "$NOPY/$t"
done
ln -sf "$STUB_BIN/agent-browser" "$NOPY/agent-browser"
out="$(env HOME="$F/home" CRAFT_TEST_MANAGED_DIR="$F/managed" STUB_DIR="$F/stub" PATH="$NOPY" bash "$HELPER" --project "$F/proj" "$PLAN_REL" 2>&1)"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == python3_not_found ]] \
  && ok "python3 missing → cannot-run" || bad "python3 missing (got: $out)"

F="$(new_fixture)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$U1")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "page_unreachable:list" \
  && ok "page unreachable → cannot-run, REASON names the page" || bad "unreachable (got: $out)"
has "$(plan_text "$F")" "- result · cannot-run" && ok "cannot-run round written" || bad "cannot-run round missing"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
pages "$F" "{\"$P\": {\"redirect\": \"http://127.0.0.1:9/login\"}}"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "redirected:list" \
  && ok "redirect away from the page (e.g. a login) → cannot-run" || bad "redirect (got: $out)"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F" STUB_BAD_VIEWPORT=1)"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "viewport_not_applied" \
  && ok "viewport not applied → cannot-run (setup verified, not trusted)" || bad "viewport (got: $out)"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- modes :: light, dark' "$P")"
out="$(run "$F" STUB_NO_MEDIA=1)"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "mode_not_applied:dark" \
  && ok "dark mode not applied → cannot-run" || bad "media (got: $out)"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
# The server is a sleep unique to this harness run: a plain `sleep 30` elsewhere on the machine (another session's
# polling loop) read as a server left behind and turned three verify rounds red (slice-114).
SRV_SLEEP="30.$$"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- server :: sleep %s :: http://127.0.0.1:9/' "$P" "$SRV_SLEEP")"
out="$(READY_TIMEOUT=2 run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "server_not_ready" \
  && ok "server never ready → cannot-run" || bad "server not ready (got: $out)"
left="$(pgrep -f "^sleep ${SRV_SLEEP//./\\.}\$" 2>/dev/null || true)"
[[ -z "$left" ]] && ok "the server's process group was killed" || bad "server process left behind: $left"
[[ -z "$(browser_calls "$F")" ]] && ok "no page measured before the server was ready" || bad "measured without a server"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
deny_rule "$F" "Bash(python3 -m http.server:*)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- server :: python3 -m http.server 8765 :: http://127.0.0.1:8765/' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "refused" \
  && ok "server command matching a deny rule → cannot-run, refused" || bad "refused (got: $out)"
has "$(plan_text "$F")" "refused" && [[ -z "$(browser_calls "$F")" ]] && ok "refused → nothing ran, the round says so" || bad "refused ran something"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
printf '%s\n' "$P" > "$F/stub/unreachable"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "page_unreachable:list" \
  && has "$(plan_text "$F")" "the browser could not open it" && ok "the browser cannot open the page → cannot-run" || bad "open failure (got: $out)"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
pages "$F" "{\"$P\": {\"status\": 404}}"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == "page_status:list:404" ]] \
  && ok "the browser gets an error page (HTTP 404) → cannot-run, never measured as a pass" || bad "browser status (got: $out)"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F" STUB_UNSTABLE=1)"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "not_settled:list@768/light" \
  && ok "a page that never holds still → cannot-run" || bad "not settled (got: $out)"
out="$(run "$F" STUB_NO_IDLE=1)"
[[ "$(field "$out" RESULT)" == pass ]] && has "$(plan_text "$F")" "network not idle" \
  && ok "network never idle → still measured once the layout holds, and the round says so" || bad "no idle (got: $out)"
out="$(run "$F" STUB_NO_SHOT=1)"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "screenshot_failed:list@768/light" \
  && ok "screenshot not written → cannot-run" || bad "screenshot (got: $out)"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
pages "$F" "{\"$P\": {\"redirect\": \"http://127.0.0.1:9/login?code=SECRETCODE#frag\"}}"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F")"
txt="$(plan_text "$F")"
has "$txt" "http://127.0.0.1:9/login" && ! has "$txt" "SECRETCODE" && ok "a redirect target is written without its query" || bad "redirect query leaked"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
ask_rule "$F" "Bash(python3 -m http.server:*)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- server :: python3 -m http.server 8765 :: http://127.0.0.1:8765/' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "refused" && [[ -z "$(browser_calls "$F")" ]] \
  && ok "server command matching an ask rule → refused, nothing ran" || bad "ask rule (got: $out)"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F" AGENT_BROWSER_RESTORE=human-key AGENT_BROWSER_SESSION_NAME=human AGENT_BROWSER_AUTO_CONNECT=1 AGENT_BROWSER_CDP=9222 \
  AGENT_BROWSER_CONFIG="$F/human-config.json" AGENT_BROWSER_NAMESPACE=human)"
[[ "$(field "$out" RESULT)" == pass && ! -f "$F/stub/env-leak" ]] \
  && ok "AGENT_BROWSER_RESTORE / SESSION_NAME / AUTO_CONNECT / CDP / CONFIG / NAMESPACE from the environment never reach agent-browser" || bad "env leak (got: $out)"

# The human's own config file (~/.agent-browser/config.json, a ./agent-browser.json) never applies: every call loads
# the empty config visual-browser.sh --neutral-config writes, afresh even over a file written there before (R1-1).
F="$(new_fixture)"; P="$(mkpage "$F" list)"
mkdir -p "$F/proj/.craft/visual"; printf '{"profile":"/human/profile"}\n' > "$F/proj/.craft/visual/neutral-config.json"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F")"
c="$(browser_calls "$F")"; total="$(grep -vc -- '--version' <<< "$c")"
withcfg="$(grep -c -- "--config $(cd "$F/proj" && pwd -P)/.craft/visual/neutral-config.json --action-policy" <<< "$c")"
[[ "$(field "$out" RESULT)" == pass && "$total" -gt 0 && "$total" == "$withcfg" ]] \
  && ok "every browser call carries --config <the neutral config> ($withcfg)" || bad "config on $withcfg of $total calls (got: $out)"
[[ ! -f "$F/stub/config-bad" && "$(cat "$F/proj/.craft/visual/neutral-config.json")" == "{}" ]] \
  && ok "the neutral config is {} on every call, written afresh over a planted one" || bad "config content ($(cat "$F/stub/config-bad" 2>/dev/null))"

F="$(new_fixture)"; mkdir -p "$F/outside"; printf '<html><body>x</body></html>\n' > "$F/outside/page.html"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page out :: file://%s/outside/page.html' "$F")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == "refused:file_outside_project:out" && -z "$(browser_calls "$F")" ]] \
  && ok "a file:// page outside the project → refused, nothing ran" || bad "file outside (got: $out)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: file://%s/proj/site/../../outside.html' "$F")"
out="$(run "$F")"
has "$(field "$out" REASON)" "refused:file_outside_project" && ok "a file:// path climbing out with .. → refused" || bad "dotdot (got: $out)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
deny_rule "$F" "Bash(agent-browser:*)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == "refused:browser:list" && -z "$(browser_calls "$F")" ]] \
  && ok "a deny rule on agent-browser → refused before any browser call" || bad "browser rule (got: $out)"

# A secret file inside the project: the secrets guard (its default patterns) refuses the Read it amounts to.
F="$(new_fixture)"; printf 'X=canary-not-a-value\n' > "$F/proj/.env"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page env :: file://%s/proj/.env' "$(cd "$F" && pwd -P)")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == "refused:secret_file:env" && -z "$(browser_calls "$F")" ]] \
  && ok "a file:// page naming a secret file in the project → refused by the secrets guard, nothing ran" || bad "secret file (got: $out)"

echo "== the dropped AGENT_BROWSER_* list has one home: scripts/visual-browser.sh (slice-114)"
n="$(grep -c '"AGENT_BROWSER_' "$HELPER")"
[[ "$n" == 0 ]] && ok "visual-measure.sh names no AGENT_BROWSER_* variable itself" || bad "visual-measure.sh carries its own list ($n quoted names)"
C="$ROOT/copy"; mkdir -p "$C/scripts" "$C/hooks"; cp "$SCRIPT_DIR"/*.sh "$C/scripts/"; cp "$SCRIPT_DIR/../hooks/"*.sh "$C/hooks/"
printf '#!/usr/bin/env bash\nexit 0\n' > "$C/scripts/visual-browser.sh"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(env HOME="$F/home" CRAFT_TEST_MANAGED_DIR="$F/managed" STUB_DIR="$F/stub" PATH="$STUB_BIN:$REAL_PATH" \
  bash "$C/scripts/visual-measure.sh" --project "$F/proj" "$PLAN_REL" 2>&1)"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == dropped_env_unavailable && -z "$(browser_calls "$F")" ]] \
  && ok "no list from visual-browser.sh → cannot-run, nothing ran" || bad "no dropped list (got: $out)"
printf '#!/usr/bin/env bash\n[[ "$1" == --dropped-env ]] && echo AGENT_BROWSER_RESTORE\nexit 0\n' > "$C/scripts/visual-browser.sh"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(env HOME="$F/home" CRAFT_TEST_MANAGED_DIR="$F/managed" STUB_DIR="$F/stub" PATH="$STUB_BIN:$REAL_PATH" \
  bash "$C/scripts/visual-measure.sh" --project "$F/proj" "$PLAN_REL" 2>&1)"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == neutral_config_unavailable && -z "$(browser_calls "$F")" ]] \
  && ok "no neutral config from visual-browser.sh → cannot-run, nothing ran" || bad "no neutral config (got: $out)"

echo "== design reference (slice-114): checked and printed, never measured or opened"
F="$(new_fixture)"; P="$(mkpage "$F" list)"; mkdir -p "$F/proj/design"; printf 'png' > "$F/proj/design/list.png"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- design :: design/list.png' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == pass && "$(field "$out" MEASURED)" == 4 && "$(field "$out" DESIGN)" == design/list.png ]] \
  && ok "a design path inside the project → pass, MEASURED=4, DESIGN=design/list.png" || bad "design path (got: $out)"
has "$(browser_calls "$F")" "list.png" && bad "the design file reached the browser" || ok "the design file is never opened by the helper"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- design :: https://design.example.org/list' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == pass && "$(field "$out" DESIGN)" == https://design.example.org/list ]] \
  && ! has "$(browser_calls "$F")" "design.example.org" \
  && ok "a design URL → pass, DESIGN=<url>, not opened" || bad "design url (got: $out)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F")"
[[ "$(field "$out" DESIGN)" == "-" ]] && ok "no design line → DESIGN=-" || bad "no design (got: $out)"
F="$(new_fixture)"; write_plan "$F" "No visual block here."
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == none && "$(field "$out" DESIGN)" == "-" ]] && ok "no block → DESIGN=-" || bad "none design (got: $out)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"; mkdir -p "$F/outside"; printf 'png' > "$F/outside/d.png"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- design :: ../outside/d.png' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == refused:design_outside_project && -z "$(browser_calls "$F")" ]] \
  && ok "a design path outside the project → refused, nothing ran" || bad "design outside (got: $out)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- design :: design/missing.png' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == malformed:design_not_found && -z "$(browser_calls "$F")" ]] \
  && ok "a design path that does not exist → cannot-run, nothing ran" || bad "design missing (got: $out)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"; printf 'X=canary-not-a-value\n' > "$F/proj/.env"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- design :: .env' "$P")"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == refused:design_secret_file && -z "$(browser_calls "$F")" ]] \
  && ! has "$(plan_text "$F")" "canary-not-a-value" \
  && ok "a design path naming a secret file → refused by the secrets guard, nothing ran" || bad "design secret (got: $out)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- design :: file:///etc/hosts' "$P")"
out="$(run "$F")"
has "$(field "$out" REASON)" "malformed:design_ref" && [[ -z "$(browser_calls "$F")" ]] \
  && ok "a design ref with another scheme (file://) → malformed" || bad "design scheme (got: $out)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"; mkdir -p "$F/proj/design"; printf 'png' > "$F/proj/design/a.png"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- design :: design/a.png\n- design :: design/a.png' "$P")"
out="$(run "$F")"
has "$(field "$out" REASON)" "second_design_line" && ok "two design lines → malformed" || bad "two design (got: $out)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"; mkdir -p "$F/proj/design"; printf 'png' > "$F/proj/design/a.png"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n\n- design :: design/a.png' "$P")"
out="$(run "$F")"
has "$(field "$out" REASON)" "visual_line_outside_block" && ok "a design line outside the block → malformed" || bad "design outside block (got: $out)"

# An internal error (a plan that is not UTF-8) still prints RESULT=cannot-run and exits 0.
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
printf '\nbroken \xff\xfe bytes\n' >> "$F/proj/$PLAN_REL"
out="$(run "$F")"; rc=$?
[[ $rc -eq 0 && "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "internal_error" \
  && ok "an internal error → RESULT=cannot-run, exit 0" || bad "internal error (rc=$rc, got: $out)"

echo "== login, isolation (slice-115: a marker is required, only restoreStatus loaded goes on)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- login :: restore myapp-dev check-text "Welcome back"' "$P")"
out="$(run "$F")"
c="$(calls "$F")"
[[ "$(field "$out" RESULT)" == pass ]] && ok "login :: restore <key> check-text → measured" || bad "restore run (got: $out)"
total="$(grep -vc -- '--version' <<< "$c")"
withflags="$(grep -c -- '--restore myapp-dev --restore-save never --restore-check-text Welcome back' <<< "$c")"
[[ "$total" -gt 0 && "$total" == "$withflags" ]] \
  && ok "every browser call carries --restore myapp-dev --restore-save never --restore-check-text ($withflags)" || bad "login flags on $withflags of $total calls"
if grep -qE $'\t''.*(^| )(cookies|storage|state)( |$)' <<< "$c"; then bad "a cookies / storage / state command was issued"; else ok "no cookies / storage / state command"; fi
cwds="$(grep -v -- '--version' <<< "$c" | cut -f1 | sort -u)"
[[ "$cwds" == "$F/proj/.craft/visual/slice-900" || "$cwds" == "$(cd "$F/proj" && pwd -P)/.craft/visual/slice-900" ]] \
  && ok "agent-browser ran inside .craft/visual/slice-900 (no project agent-browser.json)" || bad "working directory: $cwds"
[[ -z "$(field "$out" SAVE_CMD)" ]] && ok "a restored session → no SAVE_CMD=" || bad "SAVE_CMD on a pass"

F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- login :: restore myapp-dev check-url */list*' "$P")"
out="$(run "$F")"; c="$(browser_calls "$F")"
[[ "$(field "$out" RESULT)" == pass && "$(grep -c -- '--restore-check-url \*/list\*' <<< "$c")" == "$(wc -l <<< "$c" | tr -d ' ')" ]] \
  && ok "login :: restore <key> check-url <glob> → --restore-check-url on every call" || bad "check-url (got: $out)"

for bad_line in '- login :: restore myapp-dev' '- login :: restore myapp-dev check-fn "document.cookie"' \
                '- login :: restore myapp-dev check-text Welcome' '- login :: restore abcdefghijklmnopqrstuvwxyz0123456 check-text "x"'; do
  F="$(new_fixture)"; P="$(mkpage "$F" list)"
  write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n%s' "$P" "$bad_line")"
  out="$(run "$F")"
  has "$(field "$out" REASON)" "needs_check-text_or_check-url" && [[ -z "$(browser_calls "$F")" ]] \
    && ok "malformed login line → cannot-run, nothing ran: $bad_line" || bad "malformed login '$bad_line' (got: $out)"
done

for case_ in "loaded_but_invalid|session_expired:myapp-dev|no longer shows the logged-in marker" \
             "missing|session_missing:myapp-dev|nothing is saved under the key" \
             "decrypt_failed|session_not_restored:myapp-dev:decrypt_failed|restore status decrypt_failed" \
             "none|session_not_restored:myapp-dev:none|restore status none"; do
  IFS='|' read -r st reason text <<< "$case_"
  F="$(new_fixture)"; P="$(mkpage "$F" list)"
  write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- login :: restore myapp-dev check-text "Welcome back"' "$P")"
  out="$(run "$F" STUB_RESTORE_STATUS="$st")"
  sc="$(field "$out" SAVE_CMD)"
  [[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == "$reason" ]] \
    && ok "restoreStatus $st → cannot-run $reason (a failed check is exit 0 — the status decides)" || bad "status $st (got: $out)"
  has "$sc" "visual-login.sh save --project" && has "$sc" "myapp-dev $P --check-text 'Welcome back'" \
    && ok "  … with SAVE_CMD= naming visual-login.sh save, the key, the first page and the marker" || bad "  save cmd for $st: $sc"
  has "$(plan_text "$F")" "$text" && has "$(plan_text "$F")" "save it again:" && ok "  … and the round says why and how to save again" || bad "  round text for $st"
  if grep -qE $'\t''.* (eval|screenshot) ' <<< "$(browser_calls "$F")"; then bad "  $st: measured behind a session that is not restored"; else ok "  … nothing was measured or photographed"; fi
done

echo "== the action policy (slice-115): deny-default allowlist of agent-browser action names, one home"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(run "$F")"; c="$(browser_calls "$F")"
pol="$(cd "$F/proj" && pwd -P)/.craft/visual/action-policy-measure.json"
[[ "$(grep -c -- "--action-policy $pol" <<< "$c")" == "$(wc -l <<< "$c" | tr -d ' ')" && ! -f "$F/stub/policy-bad" ]] \
  && ok "every browser call carries the measure policy (default deny + allowlist)" || bad "policy on calls (got: $(head -c 300 <<< "$c"))"
pj="$(cat "$F/stub/policy-last" 2>/dev/null)"
has "$pj" '"evaluate"' && has "$pj" '"navigate"' && has "$pj" '"close"' && ! has "$pj" '"cookies' && ! has "$pj" '"storage' && ! has "$pj" '"state' \
  && ok "the measure policy allows its own actions (evaluate, navigate, close …) and no cookies / storage / state" || bad "measure policy: $pj"
n="$(grep -c '"evaluate"\|"navigate"\|cookies_get' "$HELPER")"
[[ "$n" == 0 ]] && ok "visual-measure.sh names no action itself (the list is visual-browser.sh's)" || bad "visual-measure.sh carries action names ($n)"
C2="$ROOT/copy2"; mkdir -p "$C2/scripts" "$C2/hooks"; cp "$SCRIPT_DIR"/*.sh "$C2/scripts/"; cp "$SCRIPT_DIR/../hooks/"*.sh "$C2/hooks/"
printf '#!/usr/bin/env bash\n[[ "$1" == --action-policy ]] && exit 0\nexec bash %q "$@"\n' "$SCRIPT_DIR/visual-browser.sh" > "$C2/scripts/visual-browser.sh"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(env HOME="$F/home" CRAFT_TEST_MANAGED_DIR="$F/managed" STUB_DIR="$F/stub" PATH="$STUB_BIN:$REAL_PATH" \
  bash "$C2/scripts/visual-measure.sh" --project "$F/proj" "$PLAN_REL" 2>&1)"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == action_policy_unavailable && -z "$(browser_calls "$F")" ]] \
  && ok "no policy from visual-browser.sh → cannot-run, nothing ran" || bad "no policy (got: $out)"

echo "== form login (slice-121): the tracked seed's account, typed into the page's form"
FPW="Pa55-w0rd"
form_fixture() { # → a fixture whose tracked seed holds the account
  local d; d="$(new_fixture)"
  mkdir -p "$d/proj/seed"; printf "user('demo@example.test', password: '%s');\n// demonstration\n" "$FPW" > "$d/proj/seed/users.php"
  git -C "$d/proj" add seed/users.php
  printf '%s' "$d"
}
form_line() { # form_line [url] [user] [password] [seed] [tail]
  printf -- '- login :: form %s :: "#email" = "%s" :: "#password" = "%s" :: seed %s :: %s' "${1:-http://127.0.0.1:9/login}" \
    "${2:-demo@example.test}" "${3:-$FPW}" "${4:-seed/users.php}" "${5:-check-text \"Sign out\"}"
}
form_plan() { write_plan "$1" "$(printf '<!-- craft:visual -->\n- page list :: %s\n%s' "$2" "$3")"; }
F="$(form_fixture)"; P="$(mkpage "$F" list)"; form_plan "$F" "$P" "$(form_line)"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == pass ]] && ok "login :: form → logged in and measured, nothing saved before" || bad "form pass (got: $out)"
order="$(browser_calls "$F" | grep -oE -- '--json (open|wait|get|fill|press|click) ?(http://[^ ]*|file://[^ ]*|--text|--load|url|#[a-z]*|Enter)?' | sed 's/^--json //' | head -11 | tr '\n' '|')"
[[ "$order" == "open http://127.0.0.1:9/login|wait --text|get url|fill #email|get url|fill #password|press Enter|wait --text|open $P|wait --text|open $P|" ]] \
  && ok "  … open, marker absent, the page's URL, both fields, Enter, marker, the marker on the first page — then the measure" || bad "form order: $order"
sess="$(browser_calls "$F" | grep -oE -- '--session [^ ]+' | sort -u)"; pol="$(browser_calls "$F" | grep -oE -- '--action-policy [^ ]+' | sort -u)"
[[ "$(grep -c . <<< "$sess")" == 1 && "$(grep -c . <<< "$pol")" == 1 && "$pol" == *action-policy-measure-form.json ]] && ! has "$(calls "$F")" "--restore" \
  && ok "  … one session and one policy (measure-form) on every call, no --restore" || bad "form flags: $sess / $pol"
! has "$out$(plan_text "$F" | sed -n '/^## Visual Evidence/,$p')" "$FPW" && ok "  … the password in no output and no evidence" || bad "form password leaked"
form_plan "$F" "$P" "$(form_line '' '' '' '' "submit \"button[type='submit']\" :: check-url **/home")"; : > "$F/stub/calls.log"; rm -f "$F/stub/submitted"
out="$(run "$F")"
[[ "$(field "$out" RESULT)" == pass ]] && has "$(calls "$F")" "click button[type='submit']" && has "$(calls "$F")" "wait --url **/home" && ! has "$(calls "$F")" "press Enter" \
  && ok "submit \"<button>\" → a click in place of Enter; check-url → wait --url" || bad "form submit (got: $out)"

# form_case <name> <helper dir|-> <wanted REASON> <typed: no|yes> <login line> [env…] — prints ok / bad; FORM_SETUP runs in the fixture's proj/
form_case() {
  local name="$1" want="$2" typed="$3" line="$4" f p o; shift 4
  f="$(form_fixture)"; p="$(mkpage "$f" list)"; form_plan "$f" "$p" "$line"
  [[ -n "${FORM_SETUP:-}" ]] && (cd "$f/proj" && eval "$FORM_SETUP")
  [[ -n "${FORM_RULE:-}" ]] && deny_rule "$f" "$FORM_RULE"
  o="$(run "$f" "$@")"
  FORM_SEEN="$(field "$o" RESULT)/$(field "$o" REASON)/$(has "$(calls "$f")" " fill " && echo yes || echo no)"
  [[ "$FORM_SEEN" == "cannot-run/$want/$typed" ]] && ! has "$o$(plan_text "$f" | sed -n '/^## Visual Evidence/,$p')" "$FPW" \
    && { [[ "$(browser_calls "$f" | grep -c -- ' open ')" == 0 ]] || [[ "$(browser_calls "$f" | tail -n 1)" == *" close" ]]; }
}
FCD="$(mktemp -d "$ROOT/fc.XXXXXX")"; FCN=0   # each case has a fixture of its own: they run side by side, four at a time
fc() {
  FCN=$((FCN + 1)); local out="$FCD/$(printf '%02d' "$FCN")"
  { if form_case "$@"; then echo "ok|$1 → cannot-run $2, typed: $3"; else echo "bad|$1 (got: $FORM_SEEN)"; fi > "$out"; } &
  [[ $((FCN % 4)) -ne 0 ]] || wait_fc
}
FCP=0
wait_fc() { # every case started so far has answered; a case without an answer is a failure
  local i r
  while [[ $FCP -lt $FCN ]]; do
    FCP=$((FCP + 1)); i="$FCD/$(printf '%02d' "$FCP")"
    for _ in $(seq 1 300); do [[ -s "$i" ]] && break; sleep 0.2; done
    r="$(cat "$i" 2>/dev/null)"
    case "$r" in ok\|*) ok "${r#*|}" ;; bad\|*) bad "${r#*|}" ;; *) bad "form case $FCP gave no answer" ;; esac
  done
}
FORM_SETUP='git rm -q --cached seed/users.php' fc "an untracked seed file" login_refused:seed_untracked no "$(form_line)"
fc "a missing seed file" login_refused:seed_missing no "$(form_line '' '' '' seed/none.php)"
FORM_SETUP='cp seed/users.php ../users.php' fc "a seed file outside the project" login_refused:seed_outside_project no "$(form_line '' '' '' ../users.php)"
FORM_SETUP='cp seed/users.php .env; git add -f .env' fc "a secret file as the seed, tracked or not" login_refused:seed_secret_file no "$(form_line '' '' '' .env)"
fc "a user the seed does not hold" login_refused:seed_lacks_user no "$(form_line '' other@example.test)"
fc "a password that is only part of a word in the seed" login_refused:seed_lacks_password no "$(form_line '' '' demonstr)"
fc "a login host that is not local" login_refused:host_not_local:app.example.com no "$(form_line https://app.example.com/login)"
fc "a host that only starts like a local one" login_refused:host_not_local:localhost.example.com no "$(form_line http://localhost.example.com/login)"
fc "a login page that redirects to a host that is not local" login_refused:host_not_local:sso.example.com no "$(form_line)" STUB_LANDED=https://sso.example.com/auth
fc "a marker the login page already shows" login_refused:marker_shown_logged_out no "$(form_line)" STUB_MARKER_LOGGED_OUT=1
fc "a user field that is not there" login_failed:user_field yes "$(form_line)" STUB_FAIL_AT="#email"
fc "a password field that is not there" login_failed:password_field yes "$(form_line)" STUB_FAIL_AT="#password"
fc "a marker that never appears (a wrong password)" login_failed:marker_not_shown yes "$(form_line)" STUB_NO_MARKER=1
fc "a first page that is logged out after a good login (R1-1)" login_failed:marker_not_on_first_page yes "$(form_line)" STUB_FIRST_LOGGED_OUT=1
fc "a redirect off the machine between user and password (R1-4)" login_refused:host_not_local:late.example.com yes "$(form_line)" STUB_LANDED_LATE=https://late.example.com/x
FORM_RULE='Bash(agent-browser fill:*)' fc "a deny rule on fill (D34)" "login_refused:rule:Bash(agent-browser fill:*)" no "$(form_line)"
wait_fc
for bad_line in "$(form_line '' '' '' '' 'submit "#go"')" "$(form_line ftp://localhost/login)" "$(form_line '' '' '' '' 'check-fn "x"')" \
                '- login :: form http://localhost/login :: "#e" = "a" :: "#p" = "b" :: check-text "x"'; do
  F="$(form_fixture)"; P="$(mkpage "$F" list)"; form_plan "$F" "$P" "$bad_line"; out="$(run "$F")"
  [[ "$(field "$out" REASON)" == malformed:login_form_line_* && -z "$(browser_calls "$F")" ]] && ok "a malformed form line → cannot-run, nothing ran: ${bad_line:0:60}…" || bad "malformed form '$bad_line' (got: $out)"
done
F="$(form_fixture)"; form_plan "$F" "http://localhost:9/app" "$(form_line)"; out="$(run "$F")"; out2="$(bash "$HELPER" --login --project "$F/proj" "$PLAN_REL")"
[[ "$(field "$out" REASON)" == malformed:login_host_differs_from_page_list && -z "$(browser_calls "$F")" && "$(field "$out2" LOGIN)" == malformed ]] \
  && ok "a page on another host than the login (localhost / 127.0.0.1) → cannot-run, and --login refuses the checker and the demo too (R1-1)" || bad "login host (got: $out / $out2)"
F="$(form_fixture)"; P="$(mkpage "$F" list)"; form_plan "$F" "$P" "$(form_line)"
out="$(run "$F" STUB_RELAUNCH="$P")"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == login_lost:list && "$(field "$out" MEASURED)" == 0 ]] && ok "a browser that restarted after the login → cannot-run login_lost" || bad "login_lost (got: $out)"
: > "$F/stub/calls.log"; rm -f "$F/stub/submitted"; out="$(run "$F" STUB_SESSIONS='"craft-ui-checker-slice-900","human"')"
has "$(calls "$F")" "--session craft-ui-checker-slice-900 close" && ! has "$(calls "$F")" "--session human" && ok "a checker session left open is closed before the login, no other one" || bad "leftover session"
out="$(bash "$HELPER" --login --project "$F/proj" "$PLAN_REL")"; out2="$(bash "$HELPER" --login --with-password --project "$F/proj" "$PLAN_REL")"
[[ "$(field "$out" LOGIN)" == form && "$(field "$out" LOGIN_SEED)" == seed/users.php ]] && ! has "$out" "$FPW" && [[ "$(field "$out2" LOGIN_PASSWORD)" == "$FPW" ]] \
  && ok "--login → LOGIN=form without the password; --with-password adds it" || bad "--login form (got: $out)"
FL="$SCRIPT_DIR/visual-form-login.sh"
for a in "" "--session human" "--session craft-x --restore k" "--session craft-x --profile /x" "--session craft-x --cdp 9222"; do
  read -r -a argv <<< "$a"; bash "$FL" --project "$F/proj" "$F/proj/$PLAN_REL" -- "${argv[@]}" >/dev/null 2>&1; rc=$?
  [[ $rc -eq 2 ]] && ok "visual-form-login.sh takes no such flags: '${a:-none}' → usage" || bad "form flags '$a' (rc=$rc)"
done
# mutated helper copies: each guard taken out, its case must go red
MUT="$ROOT/mut"; mkdir -p "$MUT"; cp -R "$SCRIPT_DIR" "$MUT/scripts"; cp -R "$(dirname "$SCRIPT_DIR")/hooks" "$MUT/hooks"
KEEP_HELPER="$HELPER"
mutant() { # mutant <name> <python replace: old> <new> <form_case args…>
  local name="$1" old="$2" new="$3"; shift 3
  python3 - "$SCRIPT_DIR/visual-form-login.sh" "$MUT/scripts/visual-form-login.sh" "$old" "$new" <<'PY' || { bad "mutation '$name' did not apply"; return; }
import sys
s = open(sys.argv[1]).read()
if s.count(sys.argv[3]) != 1: sys.exit(1)
open(sys.argv[2], "w").write(s.replace(sys.argv[3], sys.argv[4]))
PY
  HELPER="$MUT/scripts/visual-measure.sh"
  if form_case "$@"; then bad "mutation '$name' stayed green"; else ok "mutation: $name → correctly RED"; fi
  HELPER="$KEEP_HELPER"
}
FORM_SETUP='git rm -q --cached seed/users.php' mutant "the tracked check removed" 'end("refused", "seed_untracked")' 'pass' "untracked" login_refused:seed_untracked no "$(form_line)"
FORM_SETUP='cp seed/users.php .env; git add -f .env' mutant "the secrets guard not asked" 'if not allowed:' 'if False:' "secret" login_refused:seed_secret_file no "$(form_line '' '' '' .env)"
mutant "a value found inside a longer word" '(?!\w)' '' "part" login_refused:seed_lacks_password no "$(form_line '' '' demonstr)"
mutant "the marker not asked on the first page" 'if check == "text":
    if not ab' 'if False:
    if not ab' "first page" login_failed:marker_not_on_first_page yes "$(form_line)" STUB_FIRST_LOGGED_OUT=1
mutant "the landed host not judged" 'if not local(host_of(data["url"])):' 'if False:' "redirect" login_refused:host_not_local:sso.example.com no "$(form_line)" STUB_LANDED=https://sso.example.com/auth
mutant "the logged-out marker not judged" 'if ab(wait_for(LOGGED_OUT_MS))[0]:' 'if False:' "marker" login_refused:marker_shown_logged_out no "$(form_line)" STUB_MARKER_LOGGED_OUT=1

echo "== --login: the one reading of the login for visual-browser.sh (nothing runs, nothing is written)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- login :: restore myapp-dev check-text "Welcome back"' "$P")"
before="$(plan_text "$F")"
out="$(env HOME="$F/home" PATH="$STUB_BIN:$REAL_PATH" STUB_DIR="$F/stub" bash "$HELPER" --login --project "$F/proj" "$PLAN_REL" 2>&1)"
[[ "$(field "$out" LOGIN)" == restore && "$(field "$out" LOGIN_KEY)" == myapp-dev && "$(field "$out" LOGIN_CHECK)" == text \
   && "$(field "$out" LOGIN_VALUE)" == "Welcome back" && "$(field "$out" LOGIN_URL)" == "$P" ]] \
  && has "$(field "$out" SAVE_CMD)" "visual-login.sh save" && ok "--login → LOGIN=restore with key, check, value, first page and SAVE_CMD" || bad "--login (got: $out)"
[[ "$(plan_text "$F")" == "$before" && -z "$(calls "$F")" && ! -d "$F/proj/.craft" ]] \
  && ok "--login writes no round, drives no browser, makes no evidence directory" || bad "--login had a side effect"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
out="$(bash "$HELPER" --login --project "$F/proj" "$PLAN_REL" 2>&1)"
[[ "$(field "$out" LOGIN)" == none ]] && ok "--login, no login line → LOGIN=none" || bad "--login none (got: $out)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- login :: restore myapp-dev' "$P")"
out="$(bash "$HELPER" --login --project "$F/proj" "$PLAN_REL" 2>&1)"
[[ "$(field "$out" LOGIN)" == malformed ]] && has "$(field "$out" REASON)" "needs_check-text_or_check-url" \
  && ok "--login, a login without a marker → LOGIN=malformed" || bad "--login malformed (got: $out)"

echo "== visual-login.sh (stub browser): saves only after the marker, never while waiting"
LOGIN="$SCRIPT_DIR/visual-login.sh"
vl() { local f="$1"; shift; env HOME="$f/home" CRAFT_TEST_MANAGED_DIR="$f/managed" STUB_DIR="$f/stub" PATH="$STUB_BIN:$REAL_PATH" \
  CRAFT_TEST_VISUAL_LOGIN_HEADLESS=1 "$@"; }
F="$(new_fixture)"
out="$(vl "$F" STUB_LOGIN_SEEN=1 bash "$LOGIN" save --project "$F/proj" myapp-dev http://127.0.0.1:9/app --check-text "Welcome back" --timeout 5 2>/dev/null)"
c="$(browser_calls "$F")"
[[ "$(field "$out" RESULT)" == saved && "$(cat "$F/stub/saved" 2>/dev/null)" == myapp-dev ]] \
  && ok "the marker seen → RESULT=saved, saved once at the close" || bad "save (got: $out)"
[[ ! -f "$F/stub/launch-always" ]] && ok "the visible browser is launched with --restore-save never (no autosave while the human logs in)" || bad "launched with always"
has "$c" "--restore myapp-dev --restore-save always close" && ok "the one save is the close naming the key (the override needs it)" || bad "close override: $c"
has "$c" "wait --text Welcome back" && ok "it waits for the marker text" || bad "no wait --text"
[[ "$(field "$out" ENCRYPTED)" == no ]] && ok "no AGENT_BROWSER_ENCRYPTION_KEY → ENCRYPTED=no (D44's residual risk named)" || bad "encrypted (got: $out)"
F="$(new_fixture)"
out="$(vl "$F" bash "$LOGIN" save --project "$F/proj" myapp-dev http://127.0.0.1:9/app --check-url '*/app' --timeout 2 2>/dev/null)"
[[ "$(field "$out" RESULT)" == not-saved && "$(field "$out" REASON)" == timeout_2s && ! -f "$F/stub/saved" ]] \
  && ok "the marker never seen → not-saved timeout_2s, nothing written" || bad "timeout (got: $out)"
has "$(browser_calls "$F")" "--restore myapp-dev --restore-save never close" && ok "  … closed with --restore-save never" || bad "timeout close"
F="$(new_fixture)"
out="$(vl "$F" STUB_LOGIN_SEEN=1 STUB_RESTORE_STATUS=loaded_but_invalid bash "$LOGIN" save --project "$F/proj" myapp-dev http://127.0.0.1:9/app --check-text "Welcome back" --timeout 5 2>/dev/null)"
[[ "$(field "$out" RESULT)" == saved-unverified && "$(field "$out" REASON)" == verify_loaded_but_invalid ]] \
  && ok "a save the headless restore does not confirm → saved-unverified verify_<status>: the earlier session was replaced (R1-5)" || bad "verify (got: $out)"
# review R1-4: the marker must not show logged out
F="$(new_fixture)"
out="$(vl "$F" STUB_LOGIN_SEEN=1 bash "$LOGIN" save --project "$F/proj" myapp-dev http://127.0.0.1:9/app --check-text "Welcome back" --timeout 5 2>/dev/null)"
c="$(browser_calls "$F")"
has "$c" "--session craft-lp-" && ! has "$(grep -- '--session craft-lp-' <<< "$c")" "--restore" && [[ "$(cut -d' ' -f2 "$F/stub/probe-timeout" 2>/dev/null | sort -u)" == 3000 && "$(wc -l < "$F/stub/probe-timeout")" -eq 3 ]] \
  && ok "save first waits for the marker in a session of its own with no saved state, 3 s on each of its calls (R1-4)" || bad "probe calls: $c"
F="$(new_fixture)"
out="$(vl "$F" STUB_LOGIN_SEEN=1 STUB_MARKER_LOGGED_OUT=1 bash "$LOGIN" save --project "$F/proj" myapp-dev http://127.0.0.1:9/app --check-text "Please" --timeout 5 2>/dev/null)"; rc=$?
[[ $rc -eq 4 ]] && has "$out" "REFUSED=marker_shown_logged_out" && [[ ! -f "$F/stub/saved" ]] && ! has "$(browser_calls "$F")" "craft-login-" \
  && ok "a marker the logged-out page shows too → REFUSED=marker_shown_logged_out, nothing saved, no visible browser (R1-4)" || bad "marker logged out (rc=$rc, got: $out)"
F="$(new_fixture)"
out="$(vl "$F" STUB_LOGIN_SEEN=1 STUB_PROBE_ERROR=1 bash "$LOGIN" save --project "$F/proj" myapp-dev http://127.0.0.1:9/app --check-text "Welcome back" --timeout 5 2>/dev/null)"
[[ "$(field "$out" RESULT)" == not-saved && "$(field "$out" REASON)" == probe_error && ! -f "$F/stub/saved" ]] && has "$(field "$out" ERROR)" "Browser crashed" \
  && ok "a probe that fails other than by agent-browser's timeout → not-saved probe_error (doubt), nothing saved" || bad "probe error (got: $out)"
for st in loaded:valid loaded_but_invalid:expired missing:missing none:not-restored; do
  F="$(new_fixture)"
  out="$(vl "$F" STUB_RESTORE_STATUS="${st%%:*}" AGENT_BROWSER_ENCRYPTION_KEY=x bash "$LOGIN" check --project "$F/proj" myapp-dev http://127.0.0.1:9/app --check-text "Welcome back" 2>/dev/null)"
  [[ "$(field "$out" RESULT)" == "${st##*:}" && "$(field "$out" ENCRYPTED)" == yes && ! -f "$F/stub/saved" ]] \
    && ok "check, restoreStatus ${st%%:*} → RESULT=${st##*:}, nothing saved" || bad "check ${st%%:*} (got: $out)"
done
F="$(new_fixture)"
vl "$F" STUB_LOGIN_SEEN=1 AGENT_BROWSER_RESTORE=human AGENT_BROWSER_NAMESPACE=x bash "$LOGIN" save --project "$F/proj" k http://127.0.0.1:9/app --check-text x --timeout 5 >/dev/null 2>&1
c="$(browser_calls "$F")"
[[ ! -f "$F/stub/env-leak" && ! -f "$F/stub/policy-bad" && ! -f "$F/stub/config-bad" ]] && has "$c" "--action-policy" \
  && ok "every call: neutral config, the login policy, none of the human's AGENT_BROWSER_* session settings" || bad "login isolation"
pj="$(cat "$F/stub/policy-last" 2>/dev/null)"
! has "$pj" '"cookies' && ! has "$pj" '"storage' && ! has "$pj" '"state' && ! has "$pj" evaluate && has "$pj" '"close"' \
  && ok "the login policy holds no cookies / storage / state / evaluate" || bad "login policy: $pj"
[[ -z "$(git -C "$F/proj" status --porcelain 2>/dev/null)" && ! -d "$F/proj/.craft" ]] && ok "visual-login.sh writes nothing into the project" || bad "visual-login wrote into the project"
F="$(new_fixture)"
out="$(env HOME="$F/home" CRAFT_TEST_MANAGED_DIR="$F/managed" STUB_DIR="$F/stub" PATH="$STUB_BIN:$REAL_PATH" STUB_LOGIN_SEEN=1 \
  bash "$LOGIN" save --project "$F/proj" myapp-dev http://127.0.0.1:9/app --check-text "Welcome back" --timeout 5 2>/dev/null)"
[[ "$(field "$out" RESULT)" == saved ]] && has "$(browser_calls "$F")" "--headed" \
  && ok "the headed save starts: --headed makes the launch explicit, and the login policy allows \`launch\` (slice-115 Phase 5)" || bad "headed save (got: $out)"
F="$(new_fixture)"
VB_COPY="$ROOT/vb-nolaunch"; mkdir -p "$VB_COPY/scripts" "$VB_COPY/hooks"
cp "$SCRIPT_DIR"/*.sh "$VB_COPY/scripts/"; cp "$(dirname "$SCRIPT_DIR")/hooks/secrets-guard.sh" "$VB_COPY/hooks/"
sed -i.bak 's/^LOGIN_ACTIONS=(launch /LOGIN_ACTIONS=(/' "$VB_COPY/scripts/visual-browser.sh"
out="$(env HOME="$F/home" CRAFT_TEST_MANAGED_DIR="$F/managed" STUB_DIR="$F/stub" PATH="$STUB_BIN:$REAL_PATH" STUB_LOGIN_SEEN=1 \
  bash "$VB_COPY/scripts/visual-login.sh" save --project "$F/proj" myapp-dev http://127.0.0.1:9/app --check-text "Welcome back" --timeout 5 2>/dev/null)"
[[ "$(field "$out" RESULT)" == not-saved && "$(field "$out" REASON)" == browser_error ]] && has "$(field "$out" ERROR)" "Action 'launch' denied by policy" \
  && ok "a login policy without \`launch\` (mutated copy) → not-saved browser_error, and ERROR= names agent-browser's reason" || bad "no-launch copy (got: $out)"
F="$(new_fixture)"; deny_rule "$F" "Bash(agent-browser:*)"
out="$(vl "$F" STUB_LOGIN_SEEN=1 bash "$LOGIN" save --project "$F/proj" k http://127.0.0.1:9/app --check-text x 2>/dev/null)"; rc=$?
[[ $rc -eq 4 ]] && has "$out" "REFUSED=rule" && [[ -z "$(browser_calls "$F")" ]] && ok "a deny rule on agent-browser → refused, nothing ran (D34)" || bad "login rule (rc=$rc, got: $out)"
F="$(new_fixture)"
out="$(vl "$F" bash "$LOGIN" save --project "$F/proj" abcdefghijklmnopqrstuvwxyz0123456 http://127.0.0.1:9/app --check-text x 2>/dev/null)"; rc=$?
[[ $rc -eq 4 ]] && has "$out" "REFUSED=key" && ok "a key past 32 characters → refused (the socket path limit)" || bad "long key (rc=$rc)"
out="$(vl "$F" bash "$LOGIN" save --project "$F/proj" k ftp://x --check-text x 2>/dev/null)"; rc=$?
[[ $rc -eq 4 ]] && ok "a URL that is not http(s) → refused" || bad "url scheme (rc=$rc)"
vl "$F" bash "$LOGIN" save --project "$F/proj" k http://127.0.0.1:9/ >/dev/null 2>&1; rc=$?
[[ $rc -eq 2 ]] && ok "no marker → usage, exit 2" || bad "no marker (rc=$rc)"

echo "== bound copies of the login grammar"
T="$SCRIPT_DIR/../templates/slice-plan.md.template"
grep -qF -- '- login :: restore <key> check-text "' "$T" && grep -qF -- 'check-url <glob>' "$T" && grep -qF 'visual-login.sh save' "$T" \
  && ok "the slice template shows the login with its marker and visual-login.sh" || bad "template login copy"
if grep -qE -- '- login :: restore <key>`' "$T"; then bad "the template still shows the login without a marker"; else ok "the template has no login line without a marker"; fi

echo "== evidence"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")"
run "$F" >/dev/null
before="$(plan_text "$F")"
out="$(run "$F")"
after="$(plan_text "$F")"
[[ "$(field "$out" ROUND)" == 2 ]] && ok "second run → ROUND=2" || bad "round 2 (got: $out)"
printf '%s' "$before" > "$ROOT/before.txt"
ao="$(python3 - "$ROOT/before.txt" "$F/proj/$PLAN_REL" <<'PY'
import difflib, sys
a = open(sys.argv[1], encoding="utf-8").read().split("\n")
b = open(sys.argv[2], encoding="utf-8").read().split("\n")
ops = {t for t, *_ in difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes() if t != "equal"}
print("insert-only" if ops <= {"insert"} else "changed:" + ",".join(sorted(ops)))
PY
)"
[[ "$ao" == insert-only ]] && ok "round 1 and the rest of the plan stay byte-identical (append only)" || bad "append-only violated: $ao"
[[ -d "$F/proj/.craft/visual/slice-900/run-2" ]] && ok "run 2 has its own screenshot directory" || bad "run-2 dir missing"
st="$(git -C "$F/proj" status --porcelain --untracked-files=all -- .craft)"
[[ -z "$st" ]] && ok ".craft/visual/ ignores itself (git status shows nothing)" || bad "git status shows: $st"
td="$(cd "$F/proj" && bash "$TREE_DIRT" 2>&1)"
if has "$td" ".craft/visual"; then bad "tree-dirt-state.sh counts .craft/visual: $td"; else ok "tree-dirt-state.sh does not count .craft/visual/"; fi

F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")" no
run "$F" >/dev/null
txt="$(plan_text "$F")"
vpos="$(grep -n '^## Visual Evidence' <<< "$txt" | cut -d: -f1)"; rpos="$(grep -n '^## Recap Draft' <<< "$txt" | cut -d: -f1)"
[[ -n "$vpos" && -n "$rpos" && "$vpos" -gt "$rpos" ]] && ok "section missing, no ## Verification Evidence → appended at the end" || bad "section placement ($vpos / $rpos)"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s' "$P")" yes
run "$F" >/dev/null
txt="$(plan_text "$F")"
epos="$(grep -n '^## Verification Evidence' <<< "$txt" | cut -d: -f1)"; vpos="$(grep -n '^## Visual Evidence' <<< "$txt" | cut -d: -f1)"; rpos="$(grep -n '^## Recap Draft' <<< "$txt" | cut -d: -f1)"
[[ "$epos" -lt "$vpos" && "$vpos" -lt "$rpos" ]] && ok "section created directly after ## Verification Evidence" || bad "placement ($epos / $vpos / $rpos)"

echo "== server (a real http.server, stub browser)"
F="$(new_fixture)"; mkdir -p "$F/site"; printf '<html><body>ok</body></html>\n' > "$F/site/index.html"
PORT="$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1]);s.close()')"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page home :: http://127.0.0.1:%s/index.html\n- server :: cd %s/site && python3 -m http.server %s --bind 127.0.0.1 :: http://127.0.0.1:%s/' "$PORT" "$F" "$PORT" "$PORT")"
out="$(READY_TIMEOUT=10 run "$F")"
[[ "$(field "$out" RESULT)" == pass ]] && ok "server from the block started, ready, page measured" || bad "server run (got: $out)"
if python3 -c 'import sys,urllib.request;urllib.request.urlopen(sys.argv[1],timeout=2)' "http://127.0.0.1:$PORT/" 2>/dev/null; then
  bad "the server still answers after the run"
else ok "the server is stopped after the run"; fi

F="$(new_fixture)"; mkdir -p "$F/old" "$F/new"; printf 'old\n' > "$F/old/index.html"; printf 'new\n' > "$F/new/index.html"
PORT="$(free_port)"
(cd "$F/old" && exec python3 -m http.server "$PORT" --bind 127.0.0.1 >/dev/null 2>&1) &
echo $! > "$ROOT/srv.pid"
for _ in 1 2 3 4 5 6 7 8 9 10; do answers_http "http://127.0.0.1:$PORT/" && break; sleep 0.3; done
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page home :: http://127.0.0.1:%s/index.html\n- server :: cd %s/new && exec python3 -m http.server %s --bind 127.0.0.1 :: http://127.0.0.1:%s/' "$PORT" "$F" "$PORT" "$PORT")"
out="$(READY_TIMEOUT=5 run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == server_port_in_use && -z "$(browser_calls "$F")" ]] \
  && ok "something already on the server's port → cannot-run, nothing measured" || bad "port in use (got: $out)"
kill "$(cat "$ROOT/srv.pid")" 2>/dev/null; wait "$(cat "$ROOT/srv.pid")" 2>/dev/null; rm -f "$ROOT/srv.pid"

F="$(new_fixture)"; mkdir -p "$F/site"; printf 'ok\n' > "$F/site/index.html"
PORT="$(free_port)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page home :: http://127.0.0.1:%s/index.html\n- modes :: light, dark\n- server :: cd %s/site && (python3 -m http.server %s --bind 127.0.0.1 >/dev/null 2>&1 &) ; sleep 1 :: http://127.0.0.1:%s/' "$PORT" "$F" "$PORT" "$PORT")"
out="$(READY_TIMEOUT=10 run "$F")"
[[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "server_exited_during_run" \
  && ok "the server command gone before the run ends → cannot-run" || bad "server exited (got: $out)"
answers_http "http://127.0.0.1:$PORT/" && bad "the detached server child still answers" || ok "its process group (the detached child too) was stopped"

# A signal during the server's ready wait (a tool timeout, Esc) still stops the server's process group.
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- server :: sleep 4247 :: http://127.0.0.1:9/' "$P")"
env HOME="$F/home" CRAFT_TEST_MANAGED_DIR="$F/managed" STUB_DIR="$F/stub" PATH="$STUB_BIN:$REAL_PATH" \
  CRAFT_TEST_VISUAL_READY_TIMEOUT=30 bash "$HELPER" --project "$F/proj" "$PLAN_REL" >/dev/null 2>&1 &
hpid=$!
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do pgrep -f '^sleep 4247$' >/dev/null 2>&1 && break; sleep 0.25; done
pypid="$(pgrep -P "$hpid" 2>/dev/null | head -n 1)"
if [[ -z "$pypid" ]]; then bad "signal case: the helper's python3 was not found"; else
  kill -TERM "$pypid"; wait "$hpid" 2>/dev/null; sleep 0.3
  left="$(pgrep -f '^sleep 4247$' 2>/dev/null || true)"
  [[ -z "$left" ]] && ok "SIGTERM during the ready wait → the server's process group is stopped" || { bad "server orphaned after SIGTERM: $left"; kill $left 2>/dev/null; }
fi

echo "== --serve start|stop (slice-116: the block's server for the ui-checker, a real http.server)"
serve() { # serve <fixture> <start|stop> [env assignments…]
  local f="$1" act="$2"; shift 2
  env HOME="$f/home" CRAFT_TEST_MANAGED_DIR="$f/managed" STUB_DIR="$f/stub" PATH="$STUB_BIN:$REAL_PATH" \
    CRAFT_TEST_VISUAL_READY_TIMEOUT="${READY_TIMEOUT:-5}" "$@" \
    bash "$HELPER" --serve "$act" --project "$f/proj" "$PLAN_REL" 2>&1
}
srv_plan() { # srv_plan <fixture> <port> [server command] — a block whose server serves <fixture>/site on <port>
  local cmd="${3:-cd $1/site && exec python3 -m http.server $2 --bind 127.0.0.1}"
  mkdir -p "$1/site"; printf 'ok\n' > "$1/site/index.html"
  write_plan "$1" "$(printf '<!-- craft:visual -->\n- page home :: http://127.0.0.1:%s/index.html\n- server :: %s :: http://127.0.0.1:%s/' "$2" "$cmd" "$2")"
}
state_of() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("state"))' "$1/proj/.craft/visual/slice-900/server.json" 2>/dev/null; }

F="$(new_fixture)"; PORT="$(free_port)"; srv_plan "$F" "$PORT"
before="$(cksum < "$F/proj/$PLAN_REL")"
t0=$SECONDS; out="$(READY_TIMEOUT=10 serve "$F" start)"; took=$((SECONDS - t0))
[[ "$(field "$out" SERVER)" == started && "$(field "$out" URL)" == "http://127.0.0.1:$PORT/" && -n "$(field "$out" PGID)" ]] \
  && answers_http "http://127.0.0.1:$PORT/" && ok "start → SERVER=started, the server answers" || bad "serve start (got: $out)"
[[ $took -lt 10 ]] && ok "start returns while the server runs (its output goes to the log, not the caller's pipe)" || bad "serve start held the caller ${took}s"
[[ "$(state_of "$F")" == running && "$(field "$out" LOG)" == .craft/visual/slice-900/server.log && -f "$F/proj/.craft/visual/slice-900/server.log" ]] \
  && ok "… its state recorded in .craft/visual/<slice-id>/server.json, its output in server.log" || bad "serve state file (got: $(state_of "$F"))"
[[ -z "$(git -C "$F/proj" status --porcelain -- .craft)" ]] && ok "… and .craft/visual/ ignores itself (no dirt)" || bad "serve left dirt"
out2="$(serve "$F" start)"
[[ "$(field "$out2" SERVER)" == cannot-run && "$(field "$out2" REASON)" == "server_already_started:$(field "$out" PGID)" ]] \
  && answers_http "http://127.0.0.1:$PORT/" && ok "start twice → cannot-run server_already_started, the first one untouched" || bad "serve twice (got: $out2)"
out="$(serve "$F" stop)"
[[ "$(field "$out" SERVER)" == stopped && -z "$(field "$out" REASON)" && "$(state_of "$F")" == stopped ]] \
  && ! answers_http "http://127.0.0.1:$PORT/" && ok "stop → SERVER=stopped, the server gone, the state rewritten (not removed)" || bad "serve stop (got: $out)"
out="$(serve "$F" stop)"
[[ "$(field "$out" SERVER)" == none && "$(field "$out" REASON)" == not_started ]] && ok "stop again → none, not_started" || bad "serve stop twice (got: $out)"
[[ "$(cksum < "$F/proj/$PLAN_REL")" == "$before" ]] && ok "--serve never writes the plan" || bad "--serve wrote the plan"

# stop goes by the record: the plan's block may have changed since the start (slice-122, review R1-4)
for edited in "no server line|<!-- craft:visual -->\n- page home :: $U1" "no block|x" "a malformed block|<!-- craft:visual -->\n- page Bad! :: $U1"; do
  F="$(new_fixture)"; PORT="$(free_port)"; srv_plan "$F" "$PORT"; READY_TIMEOUT=10 serve "$F" start >/dev/null
  answers_http "http://127.0.0.1:$PORT/" || bad "serve stop, ${edited%%|*}: the server never ran — checks nothing"
  write_plan "$F" "$(printf "${edited#*|}")"
  out="$(serve "$F" stop)"
  [[ "$(field "$out" SERVER)" == stopped ]] && ! answers_http "http://127.0.0.1:$PORT/" \
    && ok "stop after the plan was edited (${edited%%|*}) → the recorded server is stopped" || bad "serve stop, ${edited%%|*} (got: $out)"
done
F="$(new_fixture)"; write_plan "$F" "no block"
out="$(serve "$F" stop)"
[[ "$(field "$out" SERVER)" == none && "$(field "$out" REASON)" == no_block && ! -e "$F/proj/.craft" ]] \
  && ok "stop with no block and no record → none, no_block, nothing created" || bad "serve stop no block (got: $out)"

F="$(new_fixture)"; PORT="$(free_port)"; srv_plan "$F" "$PORT"; deny_rule "$F" "Bash(python3:*)"
out="$(READY_TIMEOUT=3 serve "$F" start)"
[[ "$(field "$out" SERVER)" == cannot-run ]] && has "$(field "$out" REASON)" "refused:server" && ! answers_http "http://127.0.0.1:$PORT/" \
  && ok "a deny rule on the server command → refused, nothing ran" || bad "serve deny (got: $out)"
F="$(new_fixture)"; PORT="$(free_port)"; srv_plan "$F" "$PORT"; ask_rule "$F" "Bash(python3:*)"
out="$(READY_TIMEOUT=3 serve "$F" start)"
[[ "$(field "$out" SERVER)" == cannot-run ]] && has "$(field "$out" REASON)" "refused:server" && ! answers_http "http://127.0.0.1:$PORT/" \
  && ok "an ask rule → refused too, nothing ran" || bad "serve ask (got: $out)"

F="$(new_fixture)"; PORT="$(free_port)"; srv_plan "$F" "$PORT"
(cd "$F/site" && exec python3 -m http.server "$PORT" --bind 127.0.0.1 >/dev/null 2>&1) &
echo $! > "$ROOT/srv.pid"
for _ in 1 2 3 4 5 6 7 8 9 10; do answers_http "http://127.0.0.1:$PORT/" && break; sleep 0.3; done
out="$(serve "$F" start)"
[[ "$(field "$out" SERVER)" == cannot-run && "$(field "$out" REASON)" == server_port_in_use && "$(state_of "$F")" != running ]] \
  && ok "something already on the port → cannot-run server_port_in_use, nothing recorded" || bad "serve port in use (got: $out)"
kill "$(cat "$ROOT/srv.pid")" 2>/dev/null; wait "$(cat "$ROOT/srv.pid")" 2>/dev/null; rm -f "$ROOT/srv.pid"

F="$(new_fixture)"; srv_plan "$F" 9 "exec sleep 4251.$$"
out="$(READY_TIMEOUT=2 serve "$F" start)"
[[ "$(field "$out" SERVER)" == cannot-run && "$(field "$out" REASON)" == server_not_ready:timeout_2s ]] \
  && ok "never ready → cannot-run server_not_ready:timeout_2s" || bad "serve not ready (got: $out)"
sleep 0.3; left="$(pgrep -f "^sleep 4251.$$\$" 2>/dev/null || true)"
[[ -z "$left" ]] && ok "… and its process group is not left running" || { bad "serve not-ready orphan: $left"; kill $left 2>/dev/null; }

F="$(new_fixture)"; PORT="$(free_port)"
srv_plan "$F" "$PORT" "cd $F/site && { python3 -m http.server $PORT --bind 127.0.0.1 >/dev/null 2>&1 & } ; exec sleep 4252.$$"
out="$(READY_TIMEOUT=10 serve "$F" start)"
[[ "$(field "$out" SERVER)" == started ]] && ok "a server with a background child → started" || bad "serve group start (got: $out)"
out="$(serve "$F" stop)"; sleep 0.3
left="$(pgrep -f "^sleep 4252.$$\$" 2>/dev/null || true)"
[[ "$(field "$out" SERVER)" == stopped && -z "$left" ]] && ! answers_http "http://127.0.0.1:$PORT/" \
  && ok "stop ends the whole process group (the background child too)" || { bad "serve group stop (got: $out, left: $left)"; kill $left 2>/dev/null; }

# A recorded leader whose number now belongs to another process (it exited, the number was reused) is never signalled.
F="$(new_fixture)"; PORT="$(free_port)"; srv_plan "$F" "$PORT"
sleep 4253.$$ & other=$!
mkdir -p "$F/proj/.craft/visual/slice-900"
printf '{"state": "running", "pgid": %s, "lstart": "Thu Jan  1 00:00:00 1970", "url": "x", "log": "y"}' "$other" \
  > "$F/proj/.craft/visual/slice-900/server.json"
out="$(serve "$F" stop)"
if kill -0 "$other" 2>/dev/null; then
  [[ "$(field "$out" SERVER)" == stopped && "$(field "$out" REASON)" == already_gone && "$(state_of "$F")" == stopped ]] \
    && ok "a recorded number now another process's → stopped already_gone, that process untouched" || bad "serve reused pid (got: $out)"
else bad "serve signalled a process that was not its own (got: $out)"; fi
kill "$other" 2>/dev/null; wait "$other" 2>/dev/null
printf 'not json' > "$F/proj/.craft/visual/slice-900/server.json"
out="$(serve "$F" stop)"
[[ "$(field "$out" SERVER)" == cannot-run && "$(field "$out" REASON)" == server_state_unreadable ]] && ok "an unreadable state file → cannot-run (doubt)" || bad "serve bad state (got: $out)"

F="$(new_fixture)"; write_plan "$F" "$(printf '<!-- craft:visual -->\n- page home :: %s' "$U1")"
out="$(serve "$F" start)"
[[ "$(field "$out" SERVER)" == none && "$(field "$out" REASON)" == no_server_line ]] && ok "no server line → none, no_server_line" || bad "serve no line (got: $out)"
F="$(new_fixture)"; write_plan "$F" "no block"
out="$(serve "$F" start)"
[[ "$(field "$out" SERVER)" == none && "$(field "$out" REASON)" == no_block ]] && ok "no block → none, no_block" || bad "serve no block (got: $out)"
F="$(new_fixture)"; write_plan "$F" "$(printf '<!-- craft:visual -->\n- page Bad! :: %s' "$U1")"
out="$(serve "$F" start)"
[[ "$(field "$out" SERVER)" == cannot-run ]] && has "$(field "$out" REASON)" "malformed" && ok "a malformed block → cannot-run" || bad "serve malformed (got: $out)"
F="$(new_fixture)"; write_plan "$F" "x"
bash "$HELPER" --serve restart --project "$F/proj" "$PLAN_REL" >/dev/null 2>&1; rc=$?
[[ $rc -eq 2 ]] && ok "--serve <neither start nor stop> → exit 2" || bad "serve usage → exit $rc"

echo "== usage"
F="$(new_fixture)"
bash "$HELPER" --project "$F/proj" >/dev/null 2>&1; rc=$?
[[ $rc -eq 2 ]] && ok "no plan → exit 2" || bad "no plan → exit $rc"
bash "$HELPER" --project "$F/proj" .claude/plans/nope.md >/dev/null 2>&1; rc=$?
[[ $rc -eq 3 ]] && ok "plan not found → exit 3" || bad "plan not found → exit $rc"

echo "== real browser"
TC="$(PATH="$REAL_PATH" bash "$SCRIPT_DIR/check-toolchain.sh" 2>/dev/null)"
if [[ "$(field "$TC" AGENT_BROWSER)" != ok ]]; then
  echo "  SKIP  real browser run — agent-browser is $(field "$TC" AGENT_BROWSER) (not measured, not passed)"
else
  # The server comes from the block's `server` line, as a slice plan would name it (the user's real HOME: agent-browser
  # needs its browser install, so the user's own deny / ask rules judge the line too).
  F="$(new_fixture)"; mkdir -p "$F/site"
  cat > "$F/site/wide.html" <<'HTML'
<!doctype html><html><head><meta charset="utf-8"><style>body{margin:0;font-family:sans-serif}
.box{width:600px;overflow:hidden;border:1px solid #000} table.too-wide{width:900px}
.scroller{width:300px;overflow-x:auto} .scroller div{width:800px}
.sr-only{position:absolute;width:1px;height:1px;padding:0;margin:-1px;overflow:hidden;clip:rect(0,0,0,0);white-space:nowrap;border:0}</style></head>
<body><div class="box"><table class="too-wide"><tr><td>A <span class="sr-only">sort this column ascending</span></td><td>B</td></tr></table></div>
<div class="scroller"><div>scrolls on purpose</div></div></body></html>
HTML
  cat > "$F/site/late.html" <<'HTML'
<!doctype html><html><head><meta charset="utf-8"><style>body{margin:0} table.late{width:900px}</style></head>
<body><div id="app">loading</div><script>setTimeout(function () {
document.getElementById('app').innerHTML = '<table class="late"><tr><td>rendered after load</td></tr></table>';
}, 300);</script></body></html>
HTML
  cat > "$F/site/clipped.html" <<'HTML'
<!doctype html><html><head><meta charset="utf-8"><style>html,body{margin:0;overflow-x:hidden} table.cut{width:900px}</style></head>
<body><table class="cut"><tr><td>the right part cannot be reached</td></tr></table></body></html>
HTML
  cat > "$F/site/clean.html" <<'HTML'
<!doctype html><html><head><meta charset="utf-8"><style>body{margin:0} .w{max-width:100%}
.ell{width:120px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.sr-only{position:absolute;width:1px;height:1px;padding:0;margin:-1px;overflow:hidden;clip:rect(0,0,0,0);white-space:nowrap;border:0}</style></head>
<body><div class="w"><table style="width:100%"><tr><td>A</td><td>B</td></tr></table></div>
<button>x<span class="sr-only">close the dialog and return to the list</span></button>
<div class="ell">a long text that is cut with an ellipsis on purpose</div></body></html>
HTML
  PORT="$(free_port)"
  SRV_LINE="$(printf -- '- server :: cd %s/site && exec python3 -m http.server %s --bind 127.0.0.1 :: http://127.0.0.1:%s/' "$F" "$PORT" "$PORT")"
  real() { PATH="$REAL_PATH" HOME="$HOME" bash "$HELPER" --project "$F/proj" "$PLAN_REL" 2>&1; }
  write_plan "$F" "$(printf '<!-- craft:visual -->\n- page wide :: http://127.0.0.1:%s/wide.html\n- page late :: http://127.0.0.1:%s/late.html\n- page clipped :: http://127.0.0.1:%s/clipped.html\n%s' "$PORT" "$PORT" "$PORT" "$SRV_LINE")"
  out="$(real)"
  fl="$(field "$out" FAILED)"
  [[ "$(field "$out" RESULT)" == fail ]] && has "$fl" "wide@768/light" \
    && ok "real browser: the too-wide table reads fail at 768 (server from the block's line)" || bad "real wide (got: $out)"
  txt="$(plan_text "$F")"
  has "$txt" "div.box +300 px (widest: div.box > table.too-wide)" && ok "real browser: the finding names the box and table.too-wide" || bad "real wide: box / table.too-wide not named"
  if has "$txt" "sr-only"; then bad "real browser: an .sr-only label was reported as overflow"; else ok "real browser: an .sr-only label (inside the too-wide table too) is no finding"; fi
  if has "$txt" "scroller"; then bad "real browser: the intended scroll container was reported"; else ok "real browser: overflow-x:auto is no finding"; fi
  has "$fl" "late@768/light" && ok "real browser: a table a script renders 300 ms after load is seen (fail at 768)" || bad "real late render missed: $fl"
  has "$fl" "clipped@768/light" && ok "real browser: html,body{overflow-x:hidden} hides nothing (fail at 768)" || bad "real clipped body missed: $fl"
  has "$txt" "body +" && ok "real browser: the clipping body is named as body" || bad "real clipped: body not named"
  [[ -s "$F/proj/.craft/visual/slice-900/run-1/wide-768-light.png" ]] && ok "real browser: a screenshot file was written" || bad "real screenshot missing"
  answers_http "http://127.0.0.1:$PORT/" && bad "real browser: the block's server still answers after the run" || ok "real browser: the block's server is stopped after the run"
  write_plan "$F" "$(printf '<!-- craft:visual -->\n- page clean :: http://127.0.0.1:%s/clean.html\n%s' "$PORT" "$SRV_LINE")"
  out="$(real)"
  [[ "$(field "$out" RESULT)" == pass && "$(field "$out" MEASURED)" == 4 ]] \
    && ok "real browser: the clean page passes (an ellipsis and an .sr-only label are no finding)" || bad "real clean (got: $out)"
  write_plan "$F" "$(printf '<!-- craft:visual -->\n- page typo :: http://127.0.0.1:%s/no-such-page.html\n%s' "$PORT" "$SRV_LINE")"
  out="$(real)"
  [[ "$(field "$out" RESULT)" == cannot-run ]] && has "$(field "$out" REASON)" "typo" \
    && ok "real browser: a page answering 404 → cannot-run, never a pass" || bad "real 404 (got: $out)"

  # The login for real (slice-115): one URL, /app, shows "Welcome back" or "Please log in" by its cookie, and /expire
  # makes every session invalid — the expired session that shows its login at the same URL (slice-113 R1-5). Its own
  # short HOME: agent-browser's session socket path may not pass 103 bytes, and the saved session never lands in the
  # human's ~/.agent-browser.
  LH="$(mktemp -d /tmp/craft-vm.XXXXXX)"
  if ! (cd "$LH" && HOME="$LH" PATH="$REAL_PATH" agent-browser --session craft-vm-pf open about:blank >/dev/null 2>&1 \
        && HOME="$LH" PATH="$REAL_PATH" agent-browser --session craft-vm-pf close >/dev/null 2>&1); then
    echo "  SKIP  real login run — agent-browser does not start under a separate HOME here (not measured, not passed)"
  else
    LF="$(new_fixture)"; mkdir -p "$LF/site"
    cat > "$LF/site/login_server.py" <<'PY'
import http.server, secrets, sys
VALID = set(); GRANT = [False]
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        ck = dict(p.strip().split("=", 1) for p in (self.headers.get("Cookie") or "").split(";") if "=" in p)
        if self.path.startswith("/login"):
            t = secrets.token_hex(8); VALID.add(t)
            self.send_response(302); self.send_header("Set-Cookie", "sid=%s; Path=/" % t); self.send_header("Location", "/app"); self.end_headers(); return
        if self.path.startswith("/other"):   # a page the login does not reach
            self.send_response(200); self.send_header("Content-Type", "text/html"); self.end_headers(); self.wfile.write(b"<h1>Please log in</h1>"); return
        if self.path.startswith("/signin"):
            self.send_response(200); self.send_header("Content-Type", "text/html"); self.end_headers()
            self.wfile.write(b'<form method=post action=/signin><input id=email name=email><input id=pw type=password name=password><button>Sign in</button></form>'); return
        if self.path.startswith("/expire"):
            VALID.clear(); self.send_response(204); self.end_headers(); return
        if self.path.startswith("/grant"):   # the human logs in: the next page load without a session gets one
            GRANT[0] = True; self.send_response(204); self.end_headers(); return
        self.send_response(200); self.send_header("Content-Type", "text/html")
        if ck.get("sid") in VALID:
            body = "<h1>Welcome back</h1>"
        elif GRANT[0]:
            GRANT[0] = False; t = secrets.token_hex(8); VALID.add(t)
            self.send_header("Set-Cookie", "sid=%s; Path=/" % t); body = "<h1>Welcome back</h1>"
        else:   # the login page reloads itself, as a form the human submits would load the next page
            body = '<meta http-equiv="refresh" content="1"><h1>Please log in</h1>'
        self.end_headers(); self.wfile.write(body.encode())
    def do_POST(self):
        import urllib.parse
        q = urllib.parse.parse_qs(self.rfile.read(int(self.headers["Content-Length"])).decode())
        self.send_response(302)
        if q.get("email") == ["demo@example.test"] and q.get("password") == ["demo-pw"]:
            t = secrets.token_hex(8); VALID.add(t); self.send_header("Set-Cookie", "sid=%s; Path=/" % t)
        self.send_header("Location", "/app"); self.end_headers()
# threading: a browser keeps a spare connection open, and a one-connection server would then answer nobody (slice-122)
http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
PY
    LP="$(free_port)"; python3 "$LF/site/login_server.py" "$LP" & echo $! > "$ROOT/login-srv.pid"
    for _ in 1 2 3 4 5 6 7 8 9 10; do answers_http "http://127.0.0.1:$LP/app" && break; sleep 0.3; done
    KEY="vm$$"
    lreal() { PATH="$REAL_PATH" HOME="$LH" "$@" 2>&1; }
    # the human: once save's own browser runs (its socket exists), they log in there — /grant gives the next page load
    # a session, the login page reloads itself. The save opens /app, which shows "Please log in" until then, so its
    # logged-out probe (review R1-4) sees no marker. Nothing drives the helper's session from outside.
    human_logs_in() {
      local i
      for i in $(seq 1 100); do [[ -S "$LH/.agent-browser/craft-login-$KEY.sock" ]] && break; sleep 0.3; done
      sleep 1
      PATH="$REAL_PATH" python3 -c 'import sys,urllib.request;urllib.request.urlopen(sys.argv[1],timeout=5)' "http://127.0.0.1:$LP/grant" 2>/dev/null
    }
    human_logs_in & humanpid=$!
    out="$(lreal env CRAFT_TEST_VISUAL_LOGIN_HEADLESS=1 bash "$SCRIPT_DIR/visual-login.sh" save --project "$LF/proj" "$KEY" "http://127.0.0.1:$LP/app" --check-text "Welcome back" --timeout 60)"
    wait "$humanpid" 2>/dev/null
    [[ "$(field "$out" RESULT)" == saved ]] && ok "real login: visual-login.sh save → saved once the marker showed (the logged-out probe passed first)" || bad "real save (got: $out)"
    ls "$LH/.agent-browser/sessions/$KEY-"* >/dev/null 2>&1 && ok "real login: the session lies under the separate HOME's ~/.agent-browser/sessions/" || bad "real save: no state file"
    m0="$(stat -f '%m %z' "$LH/.agent-browser/sessions/$KEY-"* 2>/dev/null || stat -c '%Y %s' "$LH/.agent-browser/sessions/$KEY-"* 2>/dev/null)"
    sleep 1
    out="$(lreal env CRAFT_TEST_VISUAL_LOGIN_HEADLESS=1 bash "$SCRIPT_DIR/visual-login.sh" save --project "$LF/proj" "$KEY" "http://127.0.0.1:$LP/app" --check-text "log in" --timeout 5)"; rc=$?
    m1="$(stat -f '%m %z' "$LH/.agent-browser/sessions/$KEY-"* 2>/dev/null || stat -c '%Y %s' "$LH/.agent-browser/sessions/$KEY-"* 2>/dev/null)"
    [[ $rc -eq 4 ]] && has "$out" "REFUSED=marker_shown_logged_out" && [[ -n "$m0" && "$m0" == "$m1" ]] \
      && ok "real login: a marker the login page shows (\"log in\") → refused, the saved session as it was (R1-4)" || bad "real logged-out marker (rc=$rc m0=$m0 m1=$m1, got: $out)"
    # the premise of `launch` in every policy: a launch option makes the launch explicit and judged (slice-115 Phase 5:
    # the headed save was denied). --allow-file-access does it headless, so no window opens here.
    mkdir -p "$LF/pol/.craft/visual"
    for kind in login measure checker; do
      kp="$(bash "$SCRIPT_DIR/visual-browser.sh" --action-policy "$LF/pol" "$kind")"
      out="$(cd "$LH" && lreal agent-browser --action-policy "$kp" --session "craft-vm-l$$" --allow-file-access open "http://127.0.0.1:$LP/app")"
      lreal agent-browser --session "craft-vm-l$$" close >/dev/null
      ! has "$out" "denied by policy" && has "$out" "127.0.0.1:$LP/app" \
        && ok "real browser: the $kind policy lets an explicit launch through (a launch option, as --headed)" || bad "real $kind launch (got: $out)"
    done
    write_plan "$LF" "$(printf '<!-- craft:visual -->\n- page app :: http://127.0.0.1:%s/app\n- login :: restore %s check-text "Welcome back"' "$LP" "$KEY")"
    out="$(lreal bash "$HELPER" --project "$LF/proj" "$PLAN_REL")"
    [[ "$(field "$out" RESULT)" == pass && "$(field "$out" MEASURED)" == 4 ]] && ok "real login: a valid session → the page behind the login is measured (pass)" || bad "real valid (got: $out)"
    vb_out="$(lreal bash "$SCRIPT_DIR/visual-browser.sh" --project "$LF/proj" --slice slice-900 -- open "http://127.0.0.1:$LP/app")"
    vb_out="$(lreal bash "$SCRIPT_DIR/visual-browser.sh" --project "$LF/proj" --slice slice-900 -- get text h1)"
    has "$vb_out" "Welcome back" && ok "real login: the checker's wrapper sees the logged-in page" || bad "real wrapper valid (got: $vb_out)"
    vb_out="$(lreal bash "$SCRIPT_DIR/visual-browser.sh" --project "$LF/proj" --slice slice-900 -- cookies get)"; rc=$?
    [[ $rc -eq 4 ]] && ! has "$vb_out" "sid=" && ok "real login: the wrapper refuses cookies, no session value printed" || bad "real wrapper cookies (rc=$rc)"
    lreal bash "$SCRIPT_DIR/visual-browser.sh" --project "$LF/proj" --slice slice-900 -- close >/dev/null
    PATH="$REAL_PATH" python3 -c 'import sys,urllib.request;urllib.request.urlopen(sys.argv[1],timeout=5)' "http://127.0.0.1:$LP/expire" 2>/dev/null
    out="$(lreal bash "$HELPER" --project "$LF/proj" "$PLAN_REL")"
    [[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == "session_expired:$KEY" ]] && has "$(field "$out" SAVE_CMD)" "visual-login.sh save" \
      && ok "real login: the session expired, the login shown at the same URL → cannot-run session_expired with SAVE_CMD (R1-5)" || bad "real expired (got: $out)"
    vb_out="$(lreal bash "$SCRIPT_DIR/visual-browser.sh" --project "$LF/proj" --slice slice-900 -- open "http://127.0.0.1:$LP/app")"; rc=$?
    vb2="$(lreal bash "$SCRIPT_DIR/visual-browser.sh" --project "$LF/proj" --slice slice-900 -- get text h1)"; rc2=$?
    [[ $rc -eq 5 && $rc2 -eq 5 ]] && has "$vb_out" "SESSION=expired:$KEY" && has "$vb2" "SESSION=expired:$KEY" && ! has "$vb2" "Please log in" \
      && ok "real login: the wrapper holds the login page back on open and after (exit 5, SESSION=expired)" || bad "real wrapper expired (rc=$rc/$rc2, got: $vb_out / $vb2)"
    lreal bash "$SCRIPT_DIR/visual-browser.sh" --project "$LF/proj" --slice slice-900 -- close >/dev/null
    out="$(lreal bash "$SCRIPT_DIR/visual-login.sh" check --project "$LF/proj" "$KEY" "http://127.0.0.1:$LP/app" --check-text "Welcome back")"
    [[ "$(field "$out" RESULT)" == expired ]] && ok "real login: visual-login.sh check → expired" || bad "real check (got: $out)"
    m0="$(stat -f '%m %z' "$LH/.agent-browser/sessions/$KEY-"* 2>/dev/null || stat -c '%Y %s' "$LH/.agent-browser/sessions/$KEY-"* 2>/dev/null)"
    sleep 1
    out="$(lreal env CRAFT_TEST_VISUAL_LOGIN_HEADLESS=1 AGENT_BROWSER_AUTOSAVE_INTERVAL_MS=300 bash "$SCRIPT_DIR/visual-login.sh" save --project "$LF/proj" "$KEY" "http://127.0.0.1:$LP/app" --check-text "Welcome back" --timeout 3)"
    m1="$(stat -f '%m %z' "$LH/.agent-browser/sessions/$KEY-"* 2>/dev/null || stat -c '%Y %s' "$LH/.agent-browser/sessions/$KEY-"* 2>/dev/null)"
    [[ "$(field "$out" RESULT)" == not-saved && -n "$m0" && "$m0" == "$m1" ]] \
      && ok "real login: a save that never sees the marker leaves the saved session as it was (300 ms autosave on)" || bad "real overwrite (m0=$m0 m1=$m1, got: $out)"
    # The form login for real (slice-121): the seed's account typed into /signin, nothing saved anywhere.
    mkdir -p "$LF/proj/seed"; echo "user('demo@example.test', password: 'demo-pw'); // wrong-pw" > "$LF/proj/seed/users.php"; git -C "$LF/proj" add seed/users.php
    real_form() { write_plan "$LF" "$(printf '<!-- craft:visual -->\n- page app :: http://127.0.0.1:%s/app\n- login :: form http://127.0.0.1:%s/signin :: "#email" = "demo@example.test" :: "input[name='"'password'"']" = "%s" :: seed seed/users.php :: check-text "Welcome back"' "$LP" "$LP" "$1")"; }
    wrap() { lreal bash "$SCRIPT_DIR/visual-browser.sh" --project "$LF/proj" --slice slice-900 -- "$@"; }
    expire() { PATH="$REAL_PATH" python3 -c 'import sys,urllib.request;urllib.request.urlopen(sys.argv[1],timeout=5)' "http://127.0.0.1:$LP/expire" 2>/dev/null; }
    real_form demo-pw
    for round in "nothing saved" "every session expired on the server"; do
      out="$(lreal bash "$HELPER" --project "$LF/proj" "$PLAN_REL")"
      [[ "$(field "$out" RESULT)" == pass && "$(field "$out" MEASURED)" == 4 ]] && ok "real form login: $round → logged in, measured (pass)" || bad "real form $round (got: $out)"
      wrap open "http://127.0.0.1:$LP/app" >/dev/null; vb_out="$(wrap get text h1)"
      has "$vb_out" "Welcome back" && ok "real form login: $round → the checker's wrapper sees the logged-in page" || bad "real form wrapper $round (got: $vb_out)"
      expire   # the checker's session stays open: the next measure must close it
    done
    write_plan "$LF" "$(printf '<!-- craft:visual -->\n- page app :: http://127.0.0.1:%s/other\n- login :: form http://127.0.0.1:%s/signin :: "#email" = "demo@example.test" :: "#pw" = "demo-pw" :: seed seed/users.php :: check-text "Welcome back"' "$LP" "$LP")"
    wrap close >/dev/null
    out="$(CRAFT_TEST_VISUAL_FORM_LOGIN_MARKER_MS=4000 lreal bash "$HELPER" --project "$LF/proj" "$PLAN_REL")"
    [[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == login_failed:marker_not_on_first_page ]] \
      && ok "real form login: a first page that is logged out at its own URL, HTTP 200 → cannot-run, never measured (R1-1)" || bad "real logged-out first page (got: $out)"
    real_form wrong-pw; export CRAFT_TEST_VISUAL_FORM_LOGIN_MARKER_MS=4000   # the page answers at once; no need to wait 15 s
    out="$(lreal bash "$HELPER" --project "$LF/proj" "$PLAN_REL")"; vb_out="$(wrap open "http://127.0.0.1:$LP/app")"; rc=$?
    [[ "$(field "$out" RESULT)" == cannot-run && "$(field "$out" REASON)" == login_failed:marker_not_shown ]] && ! has "$out$(sed -n '/^## Visual Evidence/,$p' "$LF/proj/$PLAN_REL")" "wrong-pw" \
      && ok "real form login: a wrong password → cannot-run login_failed, the password nowhere" || bad "real form wrong password (got: $out)"
    [[ $rc -eq 5 ]] && has "$vb_out" "SESSION=login-failed:marker_not_shown" && ! has "$vb_out" "Please log in" && ! has "$(lreal agent-browser session list)" "craft-" \
      && ok "real form login: … the wrapper exits 5, holds the page back and leaves no session open" || bad "real form wrapper wrong (rc=$rc got: $vb_out)"
    kill "$(cat "$ROOT/login-srv.pid")" 2>/dev/null
  fi
fi

echo
[[ -n "$FAILED_CASES" ]] && echo "FAILED CASES: $FAILED_CASES"
echo "RESULT: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
