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
#   login                 `login :: restore <key>` puts --restore <key> --restore-save never on every browser call; no cookies /
#                         storage / state command is ever issued
#   design                `design :: <ref>` (slice-114): a path inside the project or an http(s) URL, printed as
#                         DESIGN=, never measured or opened; outside / missing / secret / another scheme / twice /
#                         outside the block → cannot-run, nothing ran
#   isolation             agent-browser runs with its working directory in .craft/visual/<slice-id>/ (a project's
#                         ./agent-browser.json is not picked up)
#   evidence              rounds append (Run 1 stays byte-identical), the section is created after
#                         ## Verification Evidence when missing, .craft/visual/ ignores itself (git status clean,
#                         tree-dirt-state.sh DIRTY=no)
#   server                a real `python3 -m http.server` started from the block, ready, measured, stopped
#   usage                 missing plan → exit 2, plan not found → exit 3
#   real browser          a local fixture measured by the real agent-browser: a too-wide table reads fail and
#                         names it, a clean page passes; agent-browser not usable → a visible SKIP line
#
# Stub cases point $HOME and the managed-settings directory at fixtures and put a stub `agent-browser` first
# on PATH (it logs every call with its working directory). Run it directly:
#
#   bash scripts/test-visual-measure.sh
#
# It writes nothing outside its own mktemp directory (removed on exit).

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
args=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --config) [[ "$(cat "${2:-/nonexistent}" 2>/dev/null)" == "{}" ]] || echo "${2:-none}" >> "$D/config-bad"; shift 2 ;;
    --session|--restore|--restore-save) shift 2 ;;
    --json) shift ;;
    *) args+=("$1"); shift ;;
  esac
done
okj() { echo '{"success":true,"data":{},"error":null}'; }
case "${args[0]:-}" in
  open)
    if [[ -f "$D/unreachable" ]] && grep -qxF -- "${args[1]}" "$D/unreachable"; then
      echo '{"success":false,"data":null,"error":"net::ERR_CONNECTION_REFUSED"}'; exit 1
    fi
    printf '%s' "${args[1]}" > "$D/cur"; okj ;;
  wait)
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
  close) okj ;;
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
withcfg="$(grep -c -- "--config $(cd "$F/proj" && pwd -P)/.craft/visual/neutral-config.json --session" <<< "$c")"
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

echo "== login, isolation"
F="$(new_fixture)"; P="$(mkpage "$F" list)"
write_plan "$F" "$(printf '<!-- craft:visual -->\n- page list :: %s\n- login :: restore myapp-dev' "$P")"
out="$(run "$F")"
c="$(calls "$F")"
[[ "$(field "$out" RESULT)" == pass ]] && ok "login :: restore → measured" || bad "restore run (got: $out)"
total="$(grep -vc -- '--version' <<< "$c")"; withkey="$(grep -c -- '--restore myapp-dev' <<< "$c")"
[[ "$total" -gt 0 && "$total" == "$withkey" ]] && ok "every browser call carries --restore myapp-dev ($withkey)" || bad "restore on $withkey of $total calls"
nosave="$(grep -c -- '--restore myapp-dev --restore-save never' <<< "$c")"
[[ "$nosave" == "$total" ]] && ok "every call carries --restore-save never (measuring never writes the session)" || bad "restore-save never on $nosave of $total calls"
if grep -qE $'\t''.*(^| )(cookies|storage|state)( |$)' <<< "$c"; then bad "a cookies / storage / state command was issued"; else ok "no cookies / storage / state command"; fi
cwds="$(grep -v -- '--version' <<< "$c" | cut -f1 | sort -u)"
[[ "$cwds" == "$F/proj/.craft/visual/slice-900" || "$cwds" == "$(cd "$F/proj" && pwd -P)/.craft/visual/slice-900" ]] \
  && ok "agent-browser ran inside .craft/visual/slice-900 (no project agent-browser.json)" || bad "working directory: $cwds"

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
fi

echo
[[ -n "$FAILED_CASES" ]] && echo "FAILED CASES: $FAILED_CASES"
echo "RESULT: $PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
