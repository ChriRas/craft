#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# test-acceptance-demo.sh — the acceptance at an autopilot run's end (slice-119, D44 → The hand-over).
#
# Covers scripts/epic-digest.sh --brief / --scenarios (exact blocks, same errors, the plain form untouched),
# scripts/visual-browser.sh --demo (the demo policy, its session, the visible window's flags, `record` only there and
# only with the wrapper's own path), scripts/visual-demo.sh against an agent-browser stub (start / step / stop, every
# cannot-run reason, a login, no ffmpeg, a failed step, an interrupted demo — browser and server closed after each),
# a real browser run (headless, through CRAFT_TEST_VISUAL_DEMO_HEADLESS; agent-browser or ffmpeg not usable → a SKIP
# line) and the pins on references/execute.md (gate → brief → acceptance → merge question), with mutated copies that go red.
# What it does not show: the demo in a visible window, watched by a human.

set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; REPO="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0
ok()  { printf '  PASS  %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL  %s\n' "$1"; FAIL=$((FAIL + 1)); }
expect() { if [[ "$2" == "$3" ]]; then ok "$1"; else bad "$1 — got '$2', want '$3'"; fi; }
has() { [[ "$1" == *"$2"* ]]; }
field() { sed -n "s/^$2=//p" <<< "$1" | head -n 1; }

ROOT="$(mktemp -d)"; F=""
D="$SCRIPT_DIR/visual-demo.sh"
cleanup() { [[ -n "$F" && -d "$F" ]] && demo stop >/dev/null 2>&1; rm -rf "$ROOT"; }
trap cleanup EXIT

# --- fixtures ---------------------------------------------------------------------------------------------
EPIC=.claude/plans/epic-900-demo.md
free_port() { python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])'; }
new_project() { # new_project <server line: yes|no> [<login line>] → sets F, PORT
  F="$(mktemp -d "$ROOT/p.XXXXXX")"; F="$(cd "$F" && pwd -P)"; PORT="$(free_port)"
  mkdir -p "$F/.claude/plans" "$F/.claude/project/slices" "$F/.craft/visual/epic-900" "$F/site" "$F/home/.claude" "$F/managed"
  printf '*\n' > "$F/.craft/visual/.gitignore"; : > "$F/log"
  printf '<!doctype html><title>List</title><button id="go" onclick="document.title=%sPaid%s">Mark paid</button>\n' "'" "'" > "$F/site/list.html"
  {
    printf '# Epic 900 — Demo\n\n> Status: planning\n> Epic-ID: epic-900\n> Epic-Slug: demo\n\n## Vision\n\nv\n\n## Slice Decomposition\n\n'
    printf -- '- [x] slice-901 — alpha — first\n- [x] slice-902 — beta — second\n\n## Test Strategy\n\n<!-- craft:visual -->\n'
    printf -- '- page list :: http://127.0.0.1:%s/list.html\n' "$PORT"
    [[ "$1" == yes ]] && printf -- '- server :: python3 -m http.server %s --bind 127.0.0.1 --directory site :: http://127.0.0.1:%s/list.html\n' "$PORT" "$PORT"
    [[ -n "${2:-}" ]] && printf -- '%s\n' "$2"
    printf '\n%s\n\n## Autopilot Log\n\n(no autopilot run yet)\n' "$SCRIPT"
  } > "$F/$EPIC"
  printf '# Slice 901 — Alpha\n\n## What\n\nAlpha lists invoices. More.\n\n## Follow-ups\n\n- later\n' > "$F/.claude/project/slices/slice-901-alpha.md"
  printf '# Slice 902 — Beta\n\n## What\n\nBeta prints beta.\n' > "$F/.claude/project/slices/slice-902-beta.md"
}
SCRIPT='## UX Demo Script

> Appended by a3.

### slice-901 — Alpha
- Trigger: open the list
- Try this: 1. open the list — data: a paid invoice
  2. mark it paid — data: none
- Expected: the title reads `v1. Paid` and
  stays. A second sentence.
- Checked by: suite
- Visual check: passed (check 1)

### slice-902 — Beta
- Trigger: run beta
- Visual check: no pages'

SB="$ROOT/stub"; mkdir -p "$SB"
cat > "$SB/agent-browser" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${STUB_LOG:?}"
st="${STUB_RESTORE_STATUS:-loaded}"
[[ " $* " == *" --restore "* ]] && echo "[agent-browser] restore: $st" >&2
[[ -n "${STUB_SLOW:-}" && " $* " == *"$STUB_SLOW"* ]] && sleep 2
if [[ -n "${STUB_FAIL:-}" && " $* " == *" $STUB_FAIL"* ]]; then echo "✗ ${STUB_WHY:-stub failure}" >&2; exit 1; fi
if [[ " $* " == *" record start "* ]]; then a="$*"; a="${a##* record start }"; echo film > "${a% --cursor}"; fi
# a form login (slice-121): the session is listed from its first call until close
case " $* " in
  *" session list "*) printf '{"success":true,"data":{"sessions":[%s]}}\n' "$(cat "$STUB_LOG.sess" 2>/dev/null)" ;;
  *" get url "*) echo '{"success":true,"data":{"url":"http://127.0.0.1:9/login"}}' ;;
  *" --json wait "*" --timeout 3000 "*) echo '{"success":false}'; exit 1 ;;
  *" --json wait "*) [[ -n "${STUB_NO_MARKER:-}" ]] && { echo '{"success":false}'; exit 1; }; echo '{"success":true}' ;;
  *" close "*) rm -f "$STUB_LOG.sess" ;;
  *" --json "*) echo '"craft-demo-epic-900"' > "$STUB_LOG.sess"; echo '{"success":true}' ;;
esac
[[ " $* " == *" snapshot "* ]] && echo "- button \"Mark paid\" [ref=e1]"
exit 0
STUB
chmod +x "$SB/agent-browser"
demo() { local a="$1"; shift # demo <start|step|stop> [args…] — against the stub
  env HOME="$F/home" CRAFT_TEST_MANAGED_DIR="$F/managed" STUB_LOG="$F/log" PATH="$SB:$PATH" bash "$D" "$a" --project "$F" --plan "$EPIC" "$@" 2>&1; }
start() { demo start --url "http://127.0.0.1:$PORT/list.html"; }
server_up() { python3 -c 'import socket,sys; s=socket.socket(); s.settimeout(1); sys.exit(s.connect_ex(("127.0.0.1",int(sys.argv[1]))))' "$PORT"; }
closed_all() { # closed_all <name> — no window recorded open, no server answering
  local last; last="$(head -n 1 "$F/.craft/visual/epic-900/demo-state" 2>/dev/null || echo closed)"
  if [[ "$last" == closed ]] && ! server_up; then ok "$1: window closed, server gone"; else bad "$1: state=$last, server $(server_up && echo up || echo gone)"; fi
}

echo "== epic-digest.sh --brief / --scenarios"
new_project no
dig() { (cd "$F" && CLAUDE_PROJECT_DIR="$F" bash "$SCRIPT_DIR/epic-digest.sh" "$@" 2>&1); }
expect "the brief, exactly" "$(dig --brief "$EPIC")" "✓ Autopilot — epic-900 complete: 2 slices on epic-900-demo
   slice-901 — Alpha lists invoices.
      visual: passed (check 1)
      follow-up: later
   slice-902 — Beta prints beta.
      visual: no pages
   epic check: closed — $(field "$(bash "$SCRIPT_DIR/visual-findings-state.sh" gate --project "$F" --plan "$EPIC" --branch epic-900-demo 2>/dev/null)" REASON)
   To check — 2 scenarios:
      slice-901 — Alpha: the title reads \`v1. Paid\` and stays.
      slice-902 — Beta"
body="$(awk '/^### slice-901/{f=1} /^## Autopilot Log/{f=0} f' "$F/$EPIC" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' | sed 's/^\(..*\)$/      \1/')"
expect "the click list, exactly" "$(dig --scenarios "$EPIC")" "Scenarios — where to click, what you should see (the epic plan's ## UX Demo Script):
$body"
expect "the plain form still ends in the demo script" "$(dig "$EPIC" | tail -n "$(wc -l <<< "$body")")" "$body"
expect "an unknown option → usage" "$(dig --short "$EPIC")" "ERROR=usage"
expect "an option without a plan → usage" "$(dig --brief)" "ERROR=usage"
rm "$F/.claude/project/slices/slice-902-beta.md"
expect "a missing archive fails the brief like the digest" "$(dig --brief "$EPIC")" "$(dig "$EPIC")"

echo "== visual-browser.sh --demo"
new_project no
vb() { env HOME="$F/home" CRAFT_TEST_MANAGED_DIR="$F/managed" STUB_LOG="$F/log" PATH="$SB:$PATH" bash "$SCRIPT_DIR/visual-browser.sh" "$@" 2>&1; }
vb --demo --project "$F" --slice epic-900 -- click @e1 >/dev/null
log="$(cat "$F/log")"
has "$log" "action-policy-demo.json --session craft-demo-epic-900 --headed --input-mode smooth click @e1" && ok "a demo call: its policy, its session, the visible window" || bad "demo call (log=$log)"
expect "the demo policy is the checker's plus the two recording actions" \
  "$(python3 -c 'import json,sys; a,b=(set(json.load(open(p))["allow"]) for p in sys.argv[1:]); print(sorted(a-b),sorted(b-a))' "$(vb --action-policy "$F" demo)" "$(vb --action-policy "$F" checker)")" "['recording_start', 'recording_stop'] []"
: > "$F/log"; vb --demo --project "$F" --slice epic-900 -- record start >/dev/null
has "$(cat "$F/log")" "record start $F/.craft/visual/epic-900/demo.webm --cursor" && ok "record start: the wrapper's path, the pointer shown" || bad "record start ($(cat "$F/log"))"
: > "$F/log"
for c in "record start /tmp/x.webm" "record restart" "record" "cookies" "storage local" "state save x" "eval 1" "open file:///etc/hosts" "click @e1 --profile"; do
  read -r -a argv <<< "$c"; out="$(vb --demo --project "$F" --slice epic-900 -- "${argv[@]}")"; rc=$?
  [[ $rc -eq 4 && ! -s "$F/log" ]] && ok "refused in a demo: $c" || bad "refused in a demo: $c (rc=$rc out=$out)"
done
out="$(vb --project "$F" --slice epic-900 -- record start)"; rc=$?
[[ $rc -eq 4 && ! -s "$F/log" ]] && ok "the checker may not record" || bad "the checker may record (rc=$rc)"
printf '{"permissions":{"deny":["Bash(agent-browser record:*)"]}}\n' > "$F/home/.claude/settings.json"
out="$(vb --demo --project "$F" --slice epic-900 -- record start)"; rc=$?
[[ $rc -eq 4 ]] && has "$out" "REFUSED=rule:" && ok "the user's deny rule on recording holds" || bad "deny rule (rc=$rc out=$out)"

echo "== visual-demo.sh: a whole demo"
new_project yes
out="$(start)"
expect "start" "$out" "DEMO=started
RECORDING=.craft/visual/epic-900/demo.webm"
server_up && ok "the pages' server runs during the demo" || bad "no server during the demo"
out="$(demo step -- snapshot -i)"
has "$out" "Mark paid" && [[ "$(tail -n 1 <<< "$out")" == STEP=ok ]] && ok "a step: its output, then STEP=ok" || bad "step ($out)"
for c in close "record stop"; do read -r -a argv <<< "$c"; expect "a step may not $c" "$(demo step -- "${argv[@]}")" "STEP=failed
REASON=refused:${argv[0]}"; done
out="$(STUB_FAIL="click" STUB_WHY="Element not found: @e9" demo step -- click @e9)"
expect "a step that cannot be performed → STEP=failed with why" "$(tail -n 2 <<< "$out")" "STEP=failed
REASON=✗ Element not found: @e9"
expect "stop" "$(demo stop)" "DEMO=stopped
RECORDING=.craft/visual/epic-900/demo.webm"
closed_all "after stop"
expect "stop again is harmless and claims no recording" "$(demo stop)" "DEMO=stopped
RECORDING=none"
expect "a step without a demo" "$(demo step -- snapshot)" "STEP=failed
REASON=no_demo_open"

echo "== visual-demo.sh: what goes wrong"
out="$(STUB_FAIL="record start" STUB_WHY="ffmpeg not found" start)"
expect "no ffmpeg → the demo runs, unrecorded, and says why" "$out" "DEMO=started
RECORDING=none
RECORDING_REASON=✗ ffmpeg not found"
expect "… and stop names no recording, though an older film exists" "$(demo stop)" "DEMO=stopped
RECORDING=none"
out="$(STUB_FAIL="open" STUB_WHY="net::ERR" start)"
expect "the page does not open → cannot-run" "$out" "DEMO=cannot-run
REASON=browser:✗ net::ERR"
closed_all "after a failed open"
start >/dev/null; expect "a second start replaces an interrupted demo" "$(field "$(start)" DEMO)" started
out="$(STUB_FAIL="close" demo stop)"
expect "a window that does not close is named" "$(head -n 1 <<< "$out")" "DEMO=incomplete"
server_up && bad "the server outlived a failed close" || ok "the server stops though the window did not close"
demo stop >/dev/null; closed_all "after the next stop"
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$F/site" >/dev/null 2>&1 & own=$!
for _ in $(seq 50); do server_up && break; sleep 0.1; done
expect "a server already on the port → cannot-run" "$(start)" "DEMO=cannot-run
REASON=server:server_port_in_use"
kill "$own"; wait "$own" 2>/dev/null
# [C]'s server, left by a session that died: a5-acceptance's first `stop` clears it (review R1-1)
serve() { env HOME="$F/home" CRAFT_TEST_MANAGED_DIR="$F/managed" bash "$SCRIPT_DIR/visual-measure.sh" --serve "$1" --project "$F" "$EPIC" 2>/dev/null; }
expect "the click list's server starts" "$(field "$(serve start)" SERVER)" started
expect "… a second start alone cannot run (the premise)" "$(field "$(serve start)" SERVER)" cannot-run
expect "… stop without a demo clears it" "$(field "$(demo stop)" DEMO)" stopped
expect "… and it starts again" "$(field "$(serve start)" SERVER)" started
demo stop >/dev/null; closed_all "after the click list"
# a signal while the page still opens (review R1-3)
: > "$F/log"
env HOME="$F/home" CRAFT_TEST_MANAGED_DIR="$F/managed" STUB_LOG="$F/log" STUB_SLOW=" open " PATH="$SB:$PATH" \
  bash "$D" start --project "$F" --plan "$EPIC" --url "http://127.0.0.1:$PORT/list.html" >/dev/null 2>&1 & sig=$!
for _ in $(seq 150); do grep -q ' open ' "$F/log" && break; sleep 0.1; done
server_up && ok "the signal case: the server runs when the signal comes" || bad "the signal case checks nothing: no server"
kill -TERM "$sig"; wait "$sig" 2>/dev/null; expect "a signal during start ends it" "$?" 143
closed_all "after the signal"
mv "$F/.craft/visual/epic-900" "$F/moved"
expect "no evidence directory → cannot-run" "$(start)" "DEMO=cannot-run
REASON=no_evidence_dir"
new_project yes '- login :: restore demo-key check-text "Sign out"'
out="$(STUB_RESTORE_STATUS=loaded_but_invalid start)"
expect "an expired login → cannot-run" "$(sed -n 1,2p <<< "$out")" "DEMO=cannot-run
REASON=session:expired:demo-key"
has "$(field "$out" SAVE_CMD)" "visual-login.sh" && ok "… with the command that saves it again" || bad "SAVE_CMD ($out)"
closed_all "after an expired login"
expect "a live login → started" "$(field "$(start)" DEMO)" started
has "$(cat "$F/log")" "--restore demo-key --restore-save never" && ok "… the session restored, never saved over" || bad "restore flags"
demo stop >/dev/null
new_project yes '- login :: form http://127.0.0.1:9/login :: "#email" = "demo@example.test" :: "#password" = "s3ed-pw" :: seed seed/users.txt :: check-text "Sign out"'
mkdir -p "$F/seed"; echo "demo@example.test / s3ed-pw" > "$F/seed/users.txt"; git -C "$F" init -q; git -C "$F" add seed/users.txt
out="$(STUB_NO_MARKER=1 start)"
expect "a failed form login → cannot-run, no save command" "$out" "DEMO=cannot-run
REASON=session:login-failed:marker_not_shown"
closed_all "after a failed form login"
: > "$F/log"; expect "a form login → started" "$(field "$(start)" DEMO)" started
expect "… typed once, before the recording starts" "$(grep -oE ' (fill #[a-z]+|record start) ' "$F/log" | tr -d ' \n')" "fill#emailfill#passwordrecordstart"
demo stop >/dev/null
for a in "start" "step" "stop extra" "play"; do read -r -a argv <<< "$a"
  bash "$D" "${argv[0]}" --project "$F" --plan "$EPIC" "${argv[@]:1}" >/dev/null 2>&1; expect "usage: $a" "$?" 2; done

echo "== real browser (headless)"
TC="$(bash "$SCRIPT_DIR/check-toolchain.sh" 2>/dev/null)"
if [[ "$(field "$TC" AGENT_BROWSER)" != ok ]] || ! command -v ffmpeg >/dev/null 2>&1; then
  echo "  SKIP  real browser run — agent-browser or ffmpeg not usable (not shown, not passed)"
else
  new_project yes
  real() { local a="$1"; shift; CRAFT_TEST_VISUAL_DEMO_HEADLESS=1 bash "$D" "$a" --project "$F" --plan "$EPIC" "$@" 2>&1; }
  for round in 1 2; do   # the second demo writes over the first film
    out="$(real start --url "http://127.0.0.1:$PORT/list.html")"
    expect "real demo $round: started and recording" "$out" "DEMO=started
RECORDING=.craft/visual/epic-900/demo.webm"
    out="$(real step -- click '#go')"; expect "real demo $round: the click" "$(tail -n 1 <<< "$out")" "STEP=ok"
    has "$(real step -- get title)" "Paid" && ok "real demo $round: the page shows the effect" || bad "real demo $round: no effect"
    [[ $round -eq 1 ]] && expect "real demo: a missing element fails the step" "$(field "$(real step -- click '#nope')" STEP)" failed
    out="$(real stop)"; expect "real demo $round: stopped, the film kept" "$out" "DEMO=stopped
RECORDING=.craft/visual/epic-900/demo.webm"
  done
  closed_all "after the real demo"
  film="$F/.craft/visual/epic-900/demo.webm"
  ffmpeg -v error -i "$film" -f null - 2> "$ROOT/ff" && [[ ! -s "$ROOT/ff" ]] && ok "demo.webm decodes to its end" || bad "demo.webm does not play ($(head -c 200 "$ROOT/ff"))"
fi
F=""

echo "== pins: references/execute.md"
pins() { python3 - "$1" <<'PY'
import re, sys
t = re.sub(r"\s+", " ", open(sys.argv[1], encoding="utf-8").read())
def sec(a):
    m = re.search(r"<!-- craft:anchor %s -->(.*?)(?=<!-- craft:anchor |\Z)" % a, t)
    return m.group(1) if m else ""
def order(text, items, why):
    pos, at = [], 0
    for s in items:
        at = text.find(s, at); pos.append(at)
        if at < 0: break
    if -1 in pos: print("%s: '%s'" % (why, items[len(pos) - 1]))
a5, acc = sec("a5"), sec("a5-acceptance")
order(a5, ["**The lock first:**", "epic-digest.sh", "`--brief`", "is not `no_visual_block`", "run the section `a5-acceptance` now, whole",
           "sign-off asked`", "in an epic with pages run `a5-acceptance`'s `<d> stop` first", "sign-off not logged", "release the lock",
           "craft:cache-guard arm", "Merge <epic-branch> into <trunk>?", "craft:cache-guard disarm", "whatever the choice was", "`<d> stop`"], "a5 order")
order(acc, ["Only for an epic with pages", "never a subagent", "0. **Close what a dead session left** — `<d> stop …`, always", "`DEMO=incomplete`", "acceptance asked`", "craft:cache-guard arm", "craft:choice typed", "[D] demo", "[C] click",
            "[S] skip", "craft:cache-guard disarm", "`<d> start", "SAVE_CMD=", "RECORDING_REASON=", "now: <the step> — expected:", "**halts the demo**",
            "always `<d> stop", "demo halted at", "demo shown, recording", "--serve start", "--scenarios", "acceptance: click list`",
            "acceptance: skipped`", "correction slice"], "acceptance order")
if "Merge <epic-branch>" in acc: print("the acceptance asks the merge question itself")
PY
}
out="$(pins "$REPO/references/execute.md")"; [[ -z "$out" ]] && ok "gate → brief → acceptance → merge question" || bad "pins: $out"
mutate() { # mutate <name> <old, one line> <new>
  python3 - "$REPO/references/execute.md" "$ROOT/mut" "$2" "$3" <<'PY' || { bad "mutated ($1): text not found — checks nothing"; return; }
import sys
t = open(sys.argv[1], encoding="utf-8").read()
if sys.argv[3] not in t: sys.exit(1)
open(sys.argv[2], "w", encoding="utf-8").write(t.replace(sys.argv[3], sys.argv[4], 1))
PY
  [[ -n "$(pins "$ROOT/mut")" ]] && ok "mutated ($1) → red" || bad "mutated ($1) stayed green"
}
mutate "acceptance dropped from a5" 'run the section `a5-acceptance` now, whole' 'go on'
mutate "no skip answer" '[S] skip' '[S] stop'
mutate "a failed step passed over" '**halts the demo**' 'is noted'
mutate "no stop after the demo" 'Then always `<d> stop' 'Then maybe `<d> stop'
mutate "a skip that logs nothing" 'acceptance: skipped`' 'sign-off`'
mutate "a subagent drives" 'never a subagent' 'or a subagent'
mutate "the server left running after the answer" "whatever the choice was, runs \`a5-acceptance\`'s \`<d> stop\`" "goes on"
mutate "a dead session's server left running" '0. **Close what a dead session left**' '0. **Go on**'
mutate "a server left at the sign-off stop" "in an epic with pages run \`a5-acceptance\`'s \`<d> stop\` first" 'go on'

echo; echo "RESULT: $PASS passed, $FAIL failed"; [[ $FAIL -eq 0 ]]
