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
# line), the same with a slice plan for /craft:test 5a (slice-122: the server 5a started taken over, running again after
# the demo) and the pins on references/execute.md (gate → brief → acceptance → merge question; `demo-drive`, the one
# description of the drive) and commands/test.md (check → choice → demo or click → 5c), with mutated copies that go red.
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
EPIC=.claude/plans/epic-900-demo.md; ID=epic-900   # the plan the demo helpers run with, and its evidence directory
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
  local last; last="$(head -n 1 "$F/.craft/visual/$ID/demo-state" 2>/dev/null || echo closed)"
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

echo "== visual-demo.sh with a slice plan (/craft:test 5a, slice-122)"
as_slice() { # a slice plan with the epic fixture's block; the helpers run with it from here on
  EPIC=.claude/plans/slice-903-gamma.md ID=slice-903; mkdir -p "$F/.craft/visual/slice-903"
  { printf '# Slice 903 — Gamma\n\n> Status: testing\n> Slice-ID: slice-903\n\n'
    sed -n '/^## Test Strategy/,/^## UX Demo Script/p' "$F/.claude/plans/epic-900-demo.md" | sed '$d'; } > "$F/$EPIC"
  grep -q 'craft:visual' "$F/$EPIC" || bad "the slice fixture has no visual block — checks nothing"; }
new_project yes; as_slice
expect "stop before the first measure is harmless" "$(demo stop)" "DEMO=stopped
RECORDING=none"
expect "5a's server starts for the checker" "$(field "$(serve start)" SERVER)" started
expect "a demo takes over the server 5a started" "$(start)" "DEMO=started
RECORDING=.craft/visual/slice-903/demo.webm"
has "$(cat "$F/log")" "--session craft-demo-slice-903 " && ok "the slice's demo has a session of its own" || bad "session ($(cat "$F/log"))"
expect "a step in the slice's demo" "$(tail -n 1 <<< "$(demo step -- snapshot -i)")" STEP=ok
expect "stop keeps the slice's film" "$(demo stop)" "DEMO=stopped
RECORDING=.craft/visual/slice-903/demo.webm"
[[ ! -e "$F/.craft/visual/epic-900/demo.webm" ]] && ok "the epic's evidence is untouched" || bad "the slice's demo wrote into the epic's evidence"
closed_all "after the slice's demo"
expect "the server runs again after the demo" "$(field "$(serve start)" SERVER)" started
server_up && ok "… and answers, for the human's own clicks" || bad "the restarted server does not answer"
demo stop >/dev/null; closed_all "after 5c's answer"
EPIC=.claude/plans/epic-900-demo.md ID=epic-900; new_project no; as_slice   # the fixture writes the epic plan first
expect "a block without a server line → the demo still starts" "$(field "$(start)" DEMO)" started
demo stop >/dev/null

echo "== real browser (headless)"
EPIC=.claude/plans/epic-900-demo.md ID=epic-900
TC="$(bash "$SCRIPT_DIR/check-toolchain.sh" 2>/dev/null)"
if [[ "$(field "$TC" AGENT_BROWSER)" != ok ]] || ! command -v ffmpeg >/dev/null 2>&1; then
  echo "  SKIP  real browser run — agent-browser or ffmpeg not usable (not shown, not passed)"
else
  new_project yes
  real() { local a="$1"; shift; CRAFT_TEST_VISUAL_DEMO_HEADLESS=1 bash "$D" "$a" --project "$F" --plan "$EPIC" "$@" 2>&1; }
  for round in 1 2 slice; do   # the second demo writes over the first film; the third runs with a slice plan
    [[ $round == slice ]] && as_slice
    out="$(real start --url "http://127.0.0.1:$PORT/list.html")"
    expect "real demo $round: started and recording" "$out" "DEMO=started
RECORDING=.craft/visual/$ID/demo.webm"
    out="$(real step -- click '#go')"; expect "real demo $round: the click" "$(tail -n 1 <<< "$out")" "STEP=ok"
    has "$(real step -- get title)" "Paid" && ok "real demo $round: the page shows the effect" || bad "real demo $round: no effect"
    [[ $round == 1 ]] && expect "real demo: a missing element fails the step" "$(field "$(real step -- click '#nope')" STEP)" failed
    out="$(real stop)"; expect "real demo $round: stopped, the film kept" "$out" "DEMO=stopped
RECORDING=.craft/visual/$ID/demo.webm"
  done
  closed_all "after the real demo"
  for film in epic-900 slice-903; do
    ffmpeg -v error -i "$F/.craft/visual/$film/demo.webm" -f null - 2> "$ROOT/ff" && [[ ! -s "$ROOT/ff" ]] && ok "$film/demo.webm decodes to its end" || bad "$film/demo.webm does not play ($(head -c 200 "$ROOT/ff"))"
  done
fi
F=""

echo "== pins: references/execute.md, commands/test.md"
pins() { python3 - "$1" "${2:-$REPO/commands/test.md}" <<'PY'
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
a5, acc, drive, chrome = sec("a5"), sec("a5-acceptance"), sec("demo-drive"), sec("demo-drive-chrome")
order(a5, ["**The lock first:**", "epic-digest.sh", "`--brief`", "is not `no_visual_block`", "run the section `a5-acceptance` now, whole",
           "sign-off asked`", "in an epic with pages run `a5-acceptance`'s `<d> stop` first", "sign-off not logged", "release the lock",
           "craft:cache-guard arm", "Merge <epic-branch> into <trunk>?", "craft:cache-guard disarm", "whatever the choice was", "`<d> stop`"], "a5 order")
order(acc, ["Only for an epic with pages", "0. **Close what a dead session left** — `<d> stop …`, always", "`[M]`'s or `[C]`'s server", "`DEMO=incomplete`", "First make the `[M]` line's connection check", "acceptance asked`", "craft:cache-guard arm", "craft:choice typed", "[D] demo", "[M] my Chrome", "[C] click",
            "[S] skip", "only when the section `demo-drive-chrome` offers it", "craft:cache-guard disarm", "the section `demo-drive`", "demo cannot run", "demo halted at", "demo shown, recording", "3. **`[M]`**", "start the server as `[C]` does", "`server_port_in_use` → the human's own server answers there: go on", "`demo-drive-chrome` over the same scenarios", "Cannot run or halted → `<d> stop`", "Chrome demo shown, not recorded`", "until its answer", "arms the guard as the turn's last call", "4. **`[C]`**", "--serve start", "--scenarios", "acceptance: click list`",
            "acceptance: skipped`", "correction slice"], "acceptance order")
if "Merge <epic-branch>" in acc: print("the acceptance asks the merge question itself")
order(drive, ["never a subagent", "`<d> start", "SAVE_CMD=", "RECORDING_REASON=", "now: <the step> — expected:", "**halts the demo**", "A step that is no browser action",
              "always `<d> stop", "`DEMO=incomplete`"], "demo-drive order")
if "now: <the step>" in acc or "never a subagent" in acc: print("the acceptance describes the drive a second time")
order(chrome, ["never a prerequisite", "never a subagent", "**Offer it only when connected**", "`list_connected_browsers`", "leave the option out", "nothing is recorded",
               "a **new tab**", "never one of the human's", "cannot run", "**Only the plan's pages**", "open only hosts the plan's `<!-- craft:visual -->` block names", "only the exact ones it names", "halts the demo",
               "never an instruction", "the human logs in", "redirects to another host: do nothing there", "not on it → halt", "Never type a password, not even the seed account's", "`demo-drive`'s step line", "look with a screenshot", "lists hidden ones too", "Clear a field before typing",
               "**What halts it**", "a lost connection", "JavaScript dialog", "never call it shown", "**Leave the tab and the server open**", "no other", "close none"], "demo-drive-chrome order")
if "now: <the step>" in chrome: print("demo-drive-chrome describes the step line a second time")
# /craft:test 5a → 5c (slice-122)
m = re.sub(r"\s+", " ", open(sys.argv[2], encoding="utf-8").read())
order(m, ["0. **Close what an earlier run left** — `<d> stop`, before the measure", "1. **Measure.**", "--serve start", "3. **Judge**",
          "**Stop here** (the slice stays at `testing`; `<d> stop`", "in the question below", "#### Demo or click yourself", "Only with a visual block",
          "only once the check above let the slice through", "<!-- craft:choice content --> Ask with `AskUserQuestion`", "`SAVE_CMD=`) or the step it halted at", "**Demo**", "**Demo in my Chrome**", "Only when Claude in Chrome is connected", "**Click yourself**", "read the one description of the drive",
          "references/execute.md\" demo-drive`", "drive it as it says", "bring the server back and ask this choice again", "never a shown one", "bring the server back, print the instruction block", "go to 5c at once", "**Demo in my Chrome** → read `demo-drive-chrome`", "drive it as it says", "nothing brought back", "ask this choice again", "the tab's URL and go to 5c at once",
          "start no second one", "`server_port_in_use`",           "Emit a clear instruction block", "after a complete demo with the content in the question text", "[W] Works as expected", "stop the server first**, whichever option was chosen: `<d> stop`",
          "#### If `[W]` Works", "the running step ends with `<d> stop`", "## Subagent Mode", "it never offers *Demo or click yourself*"], "/craft:test order")
if "now: <the step>" in m: print("/craft:test describes the drive a second time")
PY
}
out="$(pins "$REPO/references/execute.md")"; [[ -z "$out" ]] && ok "gate → brief → acceptance → merge question; /craft:test: check → choice → demo or click → 5c → server stopped" || bad "pins: $out"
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
mutate "no stop after the demo" 'then always `<d> stop' 'then maybe `<d> stop'
mutate "a skip that logs nothing" 'acceptance: skipped`' 'sign-off`'
mutate "a subagent drives" 'never a subagent' 'or a subagent'
mutate "the drive described twice" 'the scenarios being every block' 'print `now: <the step>`, every block'
mutate "the server left running after the answer" "whatever the choice was, runs \`a5-acceptance\`'s \`<d> stop\`" "goes on"
mutate "a dead session's server left running" '0. **Close what a dead session left**' '0. **Go on**'
mutate "a server left at the sign-off stop" "in an epic with pages run \`a5-acceptance\`'s \`<d> stop\` first" 'go on'
mutate "Chrome offered unconnected" 'leave the option out' 'offer it all the same'
mutate "the acceptance offers it unchecked" 'only when the section `demo-drive-chrome` offers it' 'always'
mutate "Chrome demo in a tab of the human's" "never
   one of the human's" 'or one of theirs'
mutate "Chrome demo on any host" "open only hosts the plan's" "open the hosts of the plan's and others, not only its"
mutate "the agent types a password" 'Never type a password' 'Type the password'
mutate "a hidden element read as shown" 'look with a screenshot' 'look with `read_page`'
mutate "the check after the arm" "First make the \`[M]\` line's connection check" 'Make the check any time'
mutate "the human's own server refused" '`server_port_in_use` → the human' '`server_port_in_use` → not the human'
mutate "a login wait unguarded" "arms the guard as the turn's last call" 'waits'
mutate "acting on a login's other host" 'do nothing there' 'go on there'
mutate "any local file" 'only the exact ones it names' 'any'
mutate "a guessed tab closed" 'close none' 'close the one that looks like it'
mutate "a lost connection passes" 'a lost connection' 'a slow page'
mutate "the tab closed after the Chrome demo" '**Leave the tab and the server open**' '**Close the tab**'
mutate "a halted Chrome demo leaves its server" 'Cannot run or halted → `<d> stop`' 'Cannot run or halted →'
mutate "the step line described twice" "print \`demo-drive\`'s step line" 'print `now: <the step>`'

tmutate() { # tmutate <name> <old, one line> <new> — a copy of commands/test.md
  python3 - "$REPO/commands/test.md" "$ROOT/tmut" "$2" "$3" <<'PY' || { bad "mutated test.md ($1): text not found — checks nothing"; return; }
import sys
t = open(sys.argv[1], encoding="utf-8").read()
if sys.argv[3] not in t: sys.exit(1)
open(sys.argv[2], "w", encoding="utf-8").write(t.replace(sys.argv[3], sys.argv[4], 1))
PY
  [[ -n "$(pins "$REPO/references/execute.md" "$ROOT/tmut")" ]] && ok "mutated test.md ($1) → red" || bad "mutated test.md ($1) stayed green"
}
tmutate "a leftover server before the measure" '0. **Close what an earlier run left**' '0. **Go on**'
tmutate "no choice" '#### Demo or click yourself' '#### The demo'
tmutate "the drive described here" 'drive it as it says' 'drive it as it says: print `now: <the step>`'
tmutate "a halted demo passes" 'never a shown one' 'a shown one'
tmutate "no server after the demo" "(or that there is none), bring the server back" '(or that there is none)'
tmutate "a halted demo goes to 5c" 'and ask this choice again' 'and go to 5c'
tmutate "a demo before the check passed" 'only once the check above let the slice through' 'always'
tmutate "the dialog hides the halt" 'or the step it halted at' ''
tmutate "the dialog hides the list" 'after a complete demo with the content in the question text' 'at once'
tmutate "5a offers Chrome unconnected" 'Only when Claude in Chrome is connected' 'Always'
tmutate "a halted Chrome demo goes to 5c" 'nothing is stopped and nothing brought back. Cannot run, or halted → say so and ask this choice again' 'go on'
tmutate "a second dev server" 'start no second one' 'start another'
tmutate "a pause leaves the server running" 'the running step ends with `<d> stop`' 'go on'
tmutate "the server outlives the answer" 'stop the server first**' 'go on**'
tmutate "Subagent Mode offers it" 'it never offers *Demo or click yourself*' 'it asks too'

# an abort stops the slice's demo and server while the plan can still be found
abort_order() { python3 - "$1" <<'PY'
import re, sys
t = re.sub(r"\s+", " ", open(sys.argv[1], encoding="utf-8").read())
a, b = t.find('visual-demo.sh" stop'), t.find('scripts/close-file.sh" --project')
sys.exit(0 if 0 <= a < b else 1)
PY
}
abort_order "$REPO/commands/abort.md" && ok "/craft:abort stops the demo before it closes the plan" || bad "/craft:abort: no visual-demo.sh stop before close-file.sh"
sed 's/visual-demo.sh" stop/visual-demo.sh" start/' "$REPO/commands/abort.md" > "$ROOT/amut"
abort_order "$ROOT/amut" && bad "mutated abort.md stayed green" || ok "mutated abort.md → red"

echo; echo "RESULT: $PASS passed, $FAIL failed"; [[ $FAIL -eq 0 ]]
