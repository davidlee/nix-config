#!/usr/bin/env bash
# Behaviour tests for hcom-run (zmux SL-001 PHASE-05, EX-2 / VT-2).
#
# Self-contained: the caller puts `hcom-run` (built with a fake `hcom` that
# reads $FAKE_HCOM_LOG), `hcom-env`, the real `zmx-new`, git, flock and
# coreutils on PATH. Everything else is built here under `mktemp -d`: a stub
# `zmx`, a `faketool`, an isolated HOME and git config, a fixture repo
# `nemesis` and its linked worktree `nemesis-ide-013`, a state dir and a
# cgroup file.
#
#   PATH=<bin with hcom-run and zmx-new>:$PATH bash hcom-run.test.sh
#
# Prints `FAIL: <case>: <why>` for the first failure and exits 1.
set -euo pipefail

# --- helpers ---------------------------------------------------------------

work=$(mktemp -d)
cleanup() { rm -rf "$work"; }
trap cleanup EXIT

case_name=''
out=''
err=''
rc=0
cases=0
hcom_log=''
tool_log=''

die() { # die <why>
  printf 'FAIL: %s: %s\n' "$case_name" "$1" >&2
  exit 97
}

fixture_fail() { # fixture_fail <why>
  printf 'FIXTURE: %s\n' "$1" >&2
  exit 1
}

assert_eq() { # assert_eq <what> <got> <want>
  if [ "$2" = "$3" ]; then
    return
  fi
  printf 'FAIL: %s: %s\n  got:  [%s]\n  want: [%s]\n' "$case_name" "$1" "$2" "$3" >&2
  exit 97
}

assert_files_eq() { # assert_files_eq <what> <got file> <want file>
  if [ ! -f "$2" ]; then
    die "$1: no file $2"
  fi
  if cmp -s "$2" "$3"; then
    return
  fi
  printf 'FAIL: %s: %s: contents differ\n  got:  [%s]\n  want: [%s]\n' \
    "$case_name" "$1" "$(cat "$2")" "$(cat "$3")" >&2
  exit 97
}

assert_contains() { # assert_contains <what> <text> <substring>
  case $2 in
  *"$3"*) return ;;
  esac
  printf 'FAIL: %s: %s: [%s] not in [%s]\n' "$case_name" "$1" "$3" "${2//$'\n'/|}" >&2
  exit 97
}

assert_only_lines_with_prefix() { # assert_only_lines_with_prefix <what> <text> <prefix>
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    case $line in
    "$3"*) ;;
    *) die "$1: line without the [$3] prefix: [$line]" ;;
    esac
  done <<<"$2"
}

line_count() { # line_count <file>
  local n=0 line
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
  done <"$1"
  printf '%s\n' "$n"
}

assert_no_log() { # assert_no_log <what> <path>
  if [ -e "$2" ]; then
    die "$1: $2 was written: [$(cat "$2")]"
  fi
}

run_hcom_run() { # run_hcom_run <dir> [ARG...]: into $work/out and $work/err
  local dir=$1
  shift
  rc=0
  (cd "$dir" && exec hcom-run "$@") >"$work/out" 2>"$work/err" || rc=$?
  out=$(cat "$work/out")
  err=$(cat "$work/err")
}

fresh_logs() { # fresh_logs <name>: the fake hcom and faketool log for one case
  hcom_log="$work/logs/hcom-$1"
  tool_log="$work/logs/tool-$1"
  rm -f "$hcom_log" "$tool_log"
  export FAKE_HCOM_LOG="$hcom_log" FAKE_TOOL_LOG="$tool_log"
}

setup() { # the per-case environment: nothing of the caller's leaks in
  unset ZMX_SESSION ZMX_STUB_LABELS ZMX_STUB_GET_FAIL JAIL_HCOM_ENROL
  unset HCOM_DIR HCOM_TAG HCOM_TERMINAL XDG_STATE_HOME XDG_RUNTIME_DIR
  export XDG_STATE_HOME="$work/state"
  export HCOM_ENV_CGROUP="$work/cgroup-ok"
  mkdir -p "$work/logs"
}

run_case() { # run_case <name>: each case in its own shell, so nothing leaks
  case_name=$1
  local status=0
  (set -euo pipefail && setup && "case_$1") || status=$?
  if [ "$status" -ne 0 ]; then
    if [ "$status" -ne 97 ]; then
      printf 'FAIL: %s: aborted with status %s\n' "$case_name" "$status" >&2
    fi
    exit 1
  fi
  cases=$((cases + 1))
  printf 'ok   %s\n' "$case_name"
}

# --- fixture ---------------------------------------------------------------

export HOME="$work/home"
export GIT_CONFIG_NOSYSTEM=1
export GIT_CEILING_DIRECTORIES="$work"
export PATH="$work/bin:$PATH"
mkdir -p "$HOME" "$work/bin"

# The stub zmx: only `get NAME` answers, from the case's environment.
# A sandboxed build has no /usr/bin/env: the shebang names this bash.
{
  printf '#!%s\n' "$BASH"
  cat <<'STUB'
set -u
if [ "${1-}" = get ] && [ "$#" -ge 2 ]; then
  if [ "${ZMX_STUB_GET_FAIL:-}" = 1 ]; then
    exit 1
  fi
  printf '%s' "${ZMX_STUB_LABELS:-}"
  exit 0
fi
exit 1
STUB
} >"$work/bin/zmx"
chmod +x "$work/bin/zmx"

# The tool hcom-run wraps: records its argv and the hcom environment.
# A sandboxed build has no /usr/bin/env: the shebang names this bash.
{
  printf '#!%s\n' "$BASH"
  cat <<'TOOL'
set -u
: >"$FAKE_TOOL_LOG"
for arg in "$@"; do
  printf '%s\n' "$arg" >>"$FAKE_TOOL_LOG"
done
printf 'env:HCOM_DIR=%s\n' "${HCOM_DIR-}" >>"$FAKE_TOOL_LOG"
printf 'env:HCOM_TAG=%s\n' "${HCOM_TAG-}" >>"$FAKE_TOOL_LOG"
printf 'env:HCOM_TERMINAL=%s\n' "${HCOM_TERMINAL-}" >>"$FAKE_TOOL_LOG"
if [ -n "${JAIL_HCOM_ENROL+x}" ]; then
  printf 'env:JAIL_HCOM_ENROL=%s\n' "$JAIL_HCOM_ENROL" >>"$FAKE_TOOL_LOG"
fi
exit "${FAKE_TOOL_EXIT:-0}"
TOOL
} >"$work/bin/faketool"
chmod +x "$work/bin/faketool"

main_dir="$work/nemesis"
worktree_dir="$work/nemesis-ide-013"
git init -q "$main_dir"
git -C "$main_dir" -c user.name=t -c user.email=t@t commit -q --allow-empty -m i
git -C "$main_dir" worktree add -q "$worktree_dir"

uid=$(id -u)
printf '0::/user.slice/user-%s.slice/user@%s.service/app.slice/run-p1-i2.scope\n' \
  "$uid" "$uid" >"$work/cgroup-ok"

# The fixture must name what the cases assume, or every failure below lies.
identity_of() { # identity_of <dir>
  (cd "$1" && exec zmx-new --identity)
}

want_identity=$'project=nemesis\nidentifier=nemesis'
got_identity=$(identity_of "$main_dir") ||
  fixture_fail "zmx-new --identity failed in $main_dir"
if [ "$got_identity" != "$want_identity" ]; then
  fixture_fail "zmx-new --identity in $main_dir printed [$got_identity]"
fi
want_identity=$'project=nemesis\nidentifier=nemesis-ide-013'
got_identity=$(identity_of "$worktree_dir") ||
  fixture_fail "zmx-new --identity failed in $worktree_dir"
if [ "$got_identity" != "$want_identity" ]; then
  fixture_fail "zmx-new --identity in $worktree_dir printed [$got_identity]"
fi

# --- cases -----------------------------------------------------------------

# 1. No session: the tool runs, unwrapped, with one line of notice.
case_1() {
  fresh_logs 1
  # The tool's own status comes back: hcom-run execs it.
  export FAKE_TOOL_EXIT=7
  run_hcom_run "$main_dir" faketool a 'b c'
  assert_eq "exit" "$rc" 7
  assert_eq "stdout" "$out" ''
  assert_eq "stderr line count" "$(line_count "$work/err")" 1
  assert_eq "stderr" "$err" 'hcom-run: no zmx session; running faketool without hcom'
  {
    printf 'a\nb c\n'
    printf 'env:HCOM_DIR=\n'
    printf 'env:HCOM_TAG=\n'
    printf 'env:HCOM_TERMINAL=\n'
  } >"$work/want1"
  assert_files_eq "faketool argv and env" "$tool_log" "$work/want1"
  assert_no_log "fake hcom" "$hcom_log"
}

# 2. hcom-env cannot name a mailbox: the tool runs, unwrapped, nothing added.
case_2() {
  fresh_logs 2
  export ZMX_SESSION=nemesis.1
  export ZMX_STUB_LABELS='project=.. id=1'
  run_hcom_run "$main_dir" faketool a 'b c'
  assert_eq "invalid label: exit" "$rc" 0
  assert_eq "invalid label: stdout" "$out" ''
  assert_contains "invalid label: hcom-env said so" "$err" 'hcom-env: '
  assert_only_lines_with_prefix "invalid label: no line of hcom-run's" "$err" 'hcom-env: '
  assert_eq "invalid label: stderr line count" "$(line_count "$work/err")" 1
  {
    printf 'a\nb c\n'
    printf 'env:HCOM_DIR=\n'
    printf 'env:HCOM_TAG=\n'
    printf 'env:HCOM_TERMINAL=\n'
  } >"$work/want2"
  assert_files_eq "invalid label: faketool argv and env" "$tool_log" "$work/want2"
  assert_no_log "invalid label: fake hcom" "$hcom_log"

  fresh_logs 2b
  export ZMX_SESSION=bad/name.1
  export ZMX_STUB_LABELS=''
  run_hcom_run "$main_dir" faketool a 'b c'
  assert_eq "invalid identifier: exit" "$rc" 0
  assert_eq "invalid identifier: stdout" "$out" ''
  assert_eq "invalid identifier: stderr line count" "$(line_count "$work/err")" 1
  assert_only_lines_with_prefix "invalid identifier: stderr" "$err" 'hcom-env: '
  assert_files_eq "invalid identifier: faketool argv and env" "$tool_log" "$work/want2"
  assert_no_log "invalid identifier: fake hcom" "$hcom_log"
}

# 3. Success: the mailbox is ensured and hcom gets the wrapped argv.
case_3() {
  fresh_logs 3
  export ZMX_SESSION=nemesis-ide-013.2
  export ZMX_STUB_LABELS='project=nemesis id=2'
  # A space in the path: the mailbox lines are read, never evaluated.
  export XDG_STATE_HOME="$work/state 3"
  local hcom_dir="$work/state 3/hcom/nemesis/.hcom"
  run_hcom_run "$worktree_dir" faketool a 'b c'
  assert_eq "exit" "$rc" 0
  assert_eq "stdout" "$out" ''
  assert_eq "stderr" "$err" ''
  {
    printf 'faketool\n--run-here\n--go\n--\n'
    printf 'a\nb c\n'
    printf 'env:HCOM_DIR=%s\n' "$hcom_dir"
    printf 'env:HCOM_TAG=nemesis-ide-013\n'
    printf 'env:HCOM_TERMINAL=zmux\n'
  } >"$work/want3"
  assert_files_eq "fake hcom argv and env" "$hcom_log" "$work/want3"
  assert_no_log "faketool (hcom should run instead)" "$tool_log"
  if [ ! -f "$hcom_dir/config.toml" ]; then
    die "no config.toml: --ensure did not run"
  fi
  if [ ! -f "$hcom_dir/config.env" ]; then
    die "no config.env: --ensure did not run"
  fi
}

# 4. The tool's own flags stay behind the `--`.
case_4() {
  fresh_logs 4
  export ZMX_SESSION=nemesis.1
  export ZMX_STUB_LABELS='project=nemesis id=1'
  local hcom_dir="$work/state/hcom/nemesis/.hcom"
  run_hcom_run "$main_dir" codex --no-daemon x
  assert_eq "exit" "$rc" 0
  assert_eq "stderr" "$err" ''
  {
    printf 'codex\n--run-here\n--go\n--\n--no-daemon\nx\n'
    printf 'env:HCOM_DIR=%s\n' "$hcom_dir"
    printf 'env:HCOM_TAG=nemesis\n'
    printf 'env:HCOM_TERMINAL=zmux\n'
  } >"$work/want4"
  assert_files_eq "fake hcom argv and env" "$hcom_log" "$work/want4"
}

# 5. hcom-env's warnings reach the caller, and hcom still runs.
case_5() {
  fresh_logs 5
  export ZMX_SESSION=nemesis.1
  export ZMX_STUB_LABELS='project=orch id=1'
  local hcom_dir="$work/state/hcom/orch/.hcom"
  run_hcom_run "$main_dir" faketool x
  assert_eq "exit" "$rc" 0
  assert_eq "stdout" "$out" ''
  assert_eq "stderr line count" "$(line_count "$work/err")" 1
  assert_eq "stderr" "$err" \
    'hcom-env: session nemesis.1 is labelled project=orch, but this directory is project nemesis; using mailbox orch'
  {
    printf 'faketool\n--run-here\n--go\n--\nx\n'
    printf 'env:HCOM_DIR=%s\n' "$hcom_dir"
    printf 'env:HCOM_TAG=nemesis\n'
    printf 'env:HCOM_TERMINAL=zmux\n'
  } >"$work/want5"
  assert_files_eq "fake hcom argv and env" "$hcom_log" "$work/want5"
}

# 6. No TOOL is a usage error.
case_6() {
  fresh_logs 6
  run_hcom_run "$main_dir"
  assert_eq "exit" "$rc" 2
  assert_eq "stdout" "$out" ''
  assert_eq "stderr line count" "$(line_count "$work/err")" 1
  assert_only_lines_with_prefix "stderr" "$err" 'hcom-run: '
  assert_no_log "fake hcom" "$hcom_log"
}

# 7. An ambient JAIL_HCOM_ENROL reaches neither hcom nor the bare tool: only
# hcom-env --enrol sets it, for a jail launcher (SL-001 PHASE-05 review F10).
case_7() {
  fresh_logs 7
  export JAIL_HCOM_ENROL=1
  export ZMX_SESSION=nemesis.1
  export ZMX_STUB_LABELS='project=nemesis id=1'
  local hcom_dir="$work/state/hcom/nemesis/.hcom"
  run_hcom_run "$main_dir" faketool x
  assert_eq "exit" "$rc" 0
  {
    printf 'faketool\n--run-here\n--go\n--\nx\n'
    printf 'env:HCOM_DIR=%s\n' "$hcom_dir"
    printf 'env:HCOM_TAG=nemesis\n'
    printf 'env:HCOM_TERMINAL=zmux\n'
  } >"$work/want7"
  assert_files_eq "fake hcom argv and env" "$hcom_log" "$work/want7"
  fresh_logs 7b
  unset ZMX_SESSION
  run_hcom_run "$main_dir" faketool y
  {
    printf 'y\n'
    printf 'env:HCOM_DIR=\n'
    printf 'env:HCOM_TAG=\n'
    printf 'env:HCOM_TERMINAL=\n'
  } >"$work/want7b"
  assert_files_eq "faketool argv and env (no session)" "$tool_log" "$work/want7b"
}

for n in 1 2 3 4 5 6 7; do
  run_case "$n"
done

printf 'hcom-run: all %s cases passed\n' "$cases"
