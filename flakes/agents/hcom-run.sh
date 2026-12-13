#!/usr/bin/env bash
# hcom-run — run a TOOL under hcom, in this session's mailbox.
#
# hcom-env names the mailbox and `--ensure` creates it with the zmux terminal
# preset; then the tool goes to hcom as `hcom TOOL --run-here --go -- ARGS`,
# so the tool keeps its own flags (`hcom-run codex --no-daemon`).
#
# A shell outside a session, or one whose mailbox cannot be named, gets the
# tool unwrapped and unchanged: one line of stderr, nothing else.
#
# `@hcom@` and `@hcom_env@` are substituted by hcom-run.nix. It adds nothing to
# the caller's PATH, so a tool is found as it would be found anyway.
set -euo pipefail

if [ $# -eq 0 ]; then
  printf 'hcom-run: usage: hcom-run TOOL [ARGS...]\n' >&2
  exit 2
fi
tool=$1
shift

# Only hcom-env --enrol sets this, for a jail launcher; a harness started here
# must not pass an ambient one on to a jail it starts (`jcx exec`).
unset JAIL_HCOM_ENROL

if [ -z "${ZMX_SESSION:-}" ]; then
  printf 'hcom-run: no zmx session; running %s without hcom\n' "$tool" >&2
  exec "$tool" "$@"
fi

# hcom-env's own line is the report of a failure; add nothing to it.
if ! mailbox=$(@hcom_env@ --ensure); then
  exec "$tool" "$@"
fi

HCOM_DIR=''
HCOM_TAG=''
while IFS='=' read -r key value; do
  case $key in
    HCOM_DIR) HCOM_DIR=$value ;;
    HCOM_TAG) HCOM_TAG=$value ;;
  esac
done <<<"$mailbox"

if [ -z "$HCOM_DIR" ] || [ -z "$HCOM_TAG" ]; then
  printf 'hcom-run: hcom-env named no mailbox; running %s without hcom\n' "$tool" >&2
  exec "$tool" "$@"
fi

export HCOM_DIR HCOM_TAG
export HCOM_TERMINAL=zmux
exec @hcom@ "$tool" --run-here --go -- "$@"
