# Slice 109 — harness-pipefail-race

> Completed: 2026-12-14
> Commits: 7593478..1b7e76e (direct on main) · roadmap B46

## What

No harness check turns red (exit 141) on a pipe into an early-exiting grep any more (B46): all 111 sites in 16 harnesses
are rebuilt, and a new lint in `scripts/test-toolchain-check.sh` goes red as soon as `… | grep -q` (or `-l` / `-m`) is
written into a harness again — the flake that turned the suite red at slice-108's commit is gone.

## Why

Under `set -o pipefail` a `grep -q` stops at its first match; a producer with output left gets SIGPIPE (exit 141) and the
check reads red — depending on file size and load, so as a flake, and a flake weakens every "keep green" gate. The lint
lives in test-toolchain-check.sh, which already runs a scanner for forbidden shell constructs with a self-test (the
harness count stays 33). The rebuild keeps the meaning: printf into grep → a here-string (exact, an empty value gives the
same one empty line), `cat` of files → grep on the files, `-v` and an empty producer guarded (an empty here-string is one
empty line, which `grep -v` would match), `| grep -q .` → `[[ -n … ]]`. B45 (clock-dependent fixtures) and `| head` stay
out.

## Walk-through

A harness run now hands grep its files or a here-string — no pipe into `grep -q` / `-l` / `-m` is left (`| head` pipes
stay, as decided). test-toolchain-check.sh scans every `scripts/test-*.sh` for that pattern (full-line comments ignored;
egrep / fgrep and a `VAR=` / `command` / `{` prefix included), shows the premise (1 MB into `grep -q` is red, grep on the
file exits 0) and self-tests its scanner on 16 bad and 11 safe forms. The rule stands once in rules.md → Code
Conventions. Evidence: the full suite twice with 6 parallel jobs, 33/33 green each.

## Decisions

- **The lint lives in `scripts/test-toolchain-check.sh`** (user): it already runs a scanner for forbidden shell
  constructs with a self-test; the harness count stays 33. *Why not* a harness of its own: 34 harnesses plus doc rows for
  one check.
- **B45 stays out** (agent): its flake points at clock-dependent fixtures in `test-usage-state.sh`, not at a pipe.
- **The rebuild preserves the producer's status where it counted** (agent): `X | grep -q` under `pipefail` also failed
  when X failed; a here-string drops that, so such a site would keep an explicit rc check. In the event no site needed
  one: wherever the producer's status counted, a failing producer yields empty output and the same verdict (review
  round 1 checked each).
- **What the lint flags** (agent): a pipe into an early-exiting `grep` (`-q`, `-l`, `-m`) — the shape whose exit status is
  always tested. `| head` (47 sites) is not linted: it sits in command substitutions whose status no harness tests;
  a later finding can widen it. Known limits of the scanner, named in the harness: an option after the pattern
  (`| grep -e x -q`), a pipe that ends one line with grep on the next, a grep behind another program (`| xargs grep -l`).

## Review

One Phase-8 round: 0 Heavy, 3 Light, all fixed in-phase — the lint's regex missed egrep / fgrep, options with a digit or
a long option first, `--max-count=1` and command prefixes (R1-1; the remaining misses are named known limits), the
premise demanded exit 141 although a parent ignoring SIGPIPE makes the producer exit 1, still red (R1-2), and the plan
and recap said "hangs", overclaimed "no pipe left" and kept the planning counts (R1-3). The reviewer read all 111 sites
and found no semantic regression; negated checks are stronger now (a SIGPIPE on a match used to make `!` a false green).

## Commits

- `7593478` — chore(plans): bump slice counter to 110
- `e8f07a4` — test(harness): rebuild pipes into early-exiting grep and lint them (B46)
- `1b7e76e` — docs(roadmap): ship B46
