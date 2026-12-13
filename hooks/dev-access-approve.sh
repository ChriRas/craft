#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# dev-access-approve.sh — PostToolUse (Read): remember an approved dev file (F14, slice-107)
#
# A Read of a declared dev file runs only after the human approved the secrets guard's `ask`. When
# that file's header carries `remember=always`, its content hash is recorded in
# `<project>/.craft/dev-access-approved`, and the next Read of the same content asks no more; a
# changed file asks again. The logic lives in secrets-guard.sh (`--post-read`), next to the checks
# it reuses — this file only gives the PostToolUse registration its own script. Silent, never
# blocks, fail-open: on any error nothing is recorded and the next Read asks again. bash 3.2.

exec "${BASH:-bash}" "$(dirname "$0")/secrets-guard.sh" --post-read
