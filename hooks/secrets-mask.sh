#!/usr/bin/env bash
#
# craft (Coding with Rules, Autonomy, Feedback, Tests)
# secrets-mask.sh — PostToolUse hook, every tool (F13, slice-110): a value from one of the project's
# secret files that a tool printed anyway reaches the model as ‹masked:KEY›. The logic lives in
# secrets-guard.sh --mask, which alone defines what a secret file is; this file only registers it.
exec "${BASH:-bash}" "$(dirname "$0")/secrets-guard.sh" --mask
