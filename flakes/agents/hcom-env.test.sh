#!/usr/bin/env bash
# Behaviour tests for hcom-env (zmux SL-001 PHASE-05, EX-1 / VT-1).
#
# Self-contained: the caller puts `hcom-env`, the real `zmx-new`, git, flock and
# coreutils on PATH. Everything else is built here under `mktemp -d`: a stub
# `zmx`, an isolated HOME and git config, a fixture repo `nemesis` and its
# linked worktree `nemesis-ide-013`, a state dir and a cgroup file.
#
#   PATH=<bin with hcom-env and zmx-new>:$PATH bash hcom-env.test.sh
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

assert_has_line() { # assert_has_line <what> <text> <exact line>
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$line" = "$3" ]; then
      return
    fi
  done <<<"$2"
  printf 'FAIL: %s: %s: no line [%s] in [%s]\n' "$case_name" "$1" "$3" "${2//$'\n'/|}" >&2
  exit 97
}

assert_no_line_prefix() { # assert_no_line_prefix <what> <text> <prefix>
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    case $line in
    "$3"*) die "$1: unexpected line [$line]" ;;
    esac
  done <<<"$2"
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

count_lines() { # count_lines <file> <exact line>
  local n=0 line
  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$line" = "$2" ]; then
      n=$((n + 1))
    fi
  done <"$1"
  printf '%s\n' "$n"
}

assert_output() { # assert_output <hcom dir> <tag>: the two-line stdout
  assert_eq "stdout" "$out" "$(printf 'HCOM_DIR=%s\nHCOM_TAG=%s' "$1" "$2")"
}

run_env() { # run_env <dir> [ARG...]: hcom-env there, into $work/out and $work/err
  local dir=$1
  shift
  rc=0
  (cd "$dir" && exec hcom-env "$@") >"$work/out" 2>"$work/err" || rc=$?
  out=$(cat "$work/out")
  err=$(cat "$work/err")
}

setup() { # the per-case environment: nothing of the caller's leaks in
  unset ZMX_SESSION ZMX_STUB_LABELS ZMX_STUB_GET_FAIL
  unset HCOM_DIR HCOM_TAG HCOM_TERMINAL XDG_STATE_HOME
  export XDG_STATE_HOME="$work/state"
  export HCOM_ENV_CGROUP="$work/cgroup-ok"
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

main_dir="$work/nemesis"
worktree_dir="$work/nemesis-ide-013"
git init -q "$main_dir"
git -C "$main_dir" -c user.name=t -c user.email=t@t commit -q --allow-empty -m i
git -C "$main_dir" worktree add -q "$worktree_dir"

uid=$(id -u)
printf '0::/user.slice/user-%s.slice/user@%s.service/app.slice/run-p1-i2.scope\n' \
  "$uid" "$uid" >"$work/cgroup-ok"

# The preset, byte for byte as the spec writes it (with its final newline).
preset="$work/preset.toml"
{
  printf '[terminal.presets.zmux]\n'
  printf 'binary = "zmx"\n'
  printf 'open = "zmx-new --detach bash {script}"\n'
  printf 'close = "zmx-new --close {id}"\n'
} >"$preset"

# terminal.active naming the preset, as --ensure adds it when it is unset.
active="$work/active.toml"
printf '[terminal]\nactive = "zmux"\n' >"$active"

# A fresh mailbox's config.toml: the active terminal, then the preset.
mailbox_config="$work/mailbox.toml"
cat "$active" "$preset" >"$mailbox_config"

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

# 1. A session label's project wins over the directory's.
case_1() {
  export ZMX_SESSION=other.4
  export ZMX_STUB_LABELS='id=4 project=nemesis'
  run_env "$worktree_dir"
  assert_eq "exit" "$rc" 0
  assert_output "$work/state/hcom/nemesis/.hcom" other
  assert_eq "stderr" "$err" ''
}

# 2. Unlabelled, dotted session: project from the directory, tag from the name.
case_2() {
  export ZMX_SESSION=nemesis-ide-013.2
  export ZMX_STUB_LABELS='id=2'
  run_env "$worktree_dir"
  assert_eq "exit" "$rc" 0
  assert_output "$work/state/hcom/nemesis/.hcom" nemesis-ide-013
  assert_eq "stderr" "$err" ''
}

# 3. Unlabelled, undotted session: both values come from the directory.
case_3() {
  export ZMX_SESSION=scratch
  export ZMX_STUB_LABELS=''
  run_env "$worktree_dir"
  assert_eq "exit" "$rc" 0
  assert_output "$work/state/hcom/nemesis/.hcom" nemesis-ide-013
  assert_eq "stderr" "$err" ''
}

# 4. A failing `zmx get` is the same as no labels.
case_4() {
  export ZMX_SESSION=nemesis-ide-013.2
  export ZMX_STUB_GET_FAIL=1
  run_env "$worktree_dir"
  assert_eq "exit" "$rc" 0
  assert_output "$work/state/hcom/nemesis/.hcom" nemesis-ide-013
  assert_eq "stderr" "$err" ''
}

# 5. A label naming another project: one stderr line, and its mailbox is used.
case_5() {
  export ZMX_SESSION=nemesis.1
  export ZMX_STUB_LABELS='project=orch id=1'
  run_env "$main_dir"
  assert_eq "exit" "$rc" 0
  assert_output "$work/state/hcom/orch/.hcom" nemesis
  assert_eq "stderr line count" "$(line_count "$work/err")" 1
  assert_eq "stderr" "$err" \
    'hcom-env: session nemesis.1 is labelled project=orch, but this directory is project nemesis; using mailbox orch'
}

# 6. No session at all: one line, exit 1, nothing on stdout.
case_6() {
  run_env "$main_dir"
  assert_eq "unset: exit" "$rc" 1
  assert_eq "unset: stdout" "$out" ''
  assert_eq "unset: stderr" "$err" 'hcom-env: no zmx session (ZMX_SESSION unset); no mailbox'

  export ZMX_SESSION=''
  run_env "$main_dir"
  assert_eq "empty: exit" "$rc" 1
  assert_eq "empty: stdout" "$out" ''
  assert_eq "empty: stderr" "$err" 'hcom-env: no zmx session (ZMX_SESSION unset); no mailbox'
}

# 7. The two lines parse with `IFS== read`, values whole, spaces and all.
case_7() {
  export XDG_STATE_HOME="$work/state with space"
  export ZMX_SESSION=nemesis-ide-013.2
  export ZMX_STUB_LABELS='id=2'
  run_env "$worktree_dir"
  assert_eq "exit" "$rc" 0
  assert_eq "stderr" "$err" ''
  local keys=() vals=() key='' val=''
  # IFS is "=", spelled IFS== as the spec writes it (VT-1).
  # shellcheck disable=SC1097
  while IFS== read -r key val; do
    keys+=("$key")
    vals+=("$val")
  done <<<"$out"
  assert_eq "line count" "${#keys[@]}" 2
  assert_eq "key 1" "${keys[0]:-}" HCOM_DIR
  assert_eq "key 2" "${keys[1]:-}" HCOM_TAG
  assert_eq "value 1" "${vals[0]:-}" "$work/state with space/hcom/nemesis/.hcom"
  assert_eq "value 2" "${vals[1]:-}" nemesis-ide-013
}

# 8. Without XDG_STATE_HOME the state lives under $HOME.
case_8() {
  unset XDG_STATE_HOME
  export ZMX_SESSION=nemesis.1
  export ZMX_STUB_LABELS='project=nemesis id=1'
  run_env "$main_dir"
  assert_eq "exit" "$rc" 0
  assert_output "$HOME/.local/state/hcom/nemesis/.hcom" nemesis
  assert_eq "stderr" "$err" ''
}

# 9. A newline in HOME or XDG_STATE_HOME is refused.
case_9() {
  export ZMX_SESSION=nemesis.1
  export ZMX_STUB_LABELS='project=nemesis id=1'

  export XDG_STATE_HOME="$work/state"$'\n'"bad"
  run_env "$main_dir" --ensure
  assert_eq "XDG_STATE_HOME: exit" "$rc" 1
  assert_eq "XDG_STATE_HOME: stdout" "$out" ''
  assert_eq "XDG_STATE_HOME: stderr lines" "$(line_count "$work/err")" 1
  assert_contains "XDG_STATE_HOME: stderr" "$err" 'hcom-env: '

  unset XDG_STATE_HOME
  export HOME="$HOME"$'\n'"bad"
  run_env "$main_dir" --ensure
  assert_eq "HOME: exit" "$rc" 1
  assert_eq "HOME: stdout" "$out" ''
  assert_eq "HOME: stderr lines" "$(line_count "$work/err")" 1
  assert_contains "HOME: stderr" "$err" 'hcom-env: '
}

# 10. A token that is not a safe path component is refused.
case_10() {
  export ZMX_SESSION=nemesis.1

  export ZMX_STUB_LABELS='project=.. id=1'
  run_env "$main_dir"
  assert_eq "project=..: exit" "$rc" 1
  assert_eq "project=..: stdout" "$out" ''
  assert_contains "project=..: stderr names the value" "$err" '..'
  assert_only_lines_with_prefix "project=..: stderr" "$err" 'hcom-env: '
  assert_eq "project=..: stderr lines" "$(line_count "$work/err")" 1

  export ZMX_STUB_LABELS='project=a/b id=1'
  run_env "$main_dir"
  assert_eq "project=a/b: exit" "$rc" 1
  assert_eq "project=a/b: stdout" "$out" ''
  assert_contains "project=a/b: stderr names the value" "$err" 'a/b'
  assert_only_lines_with_prefix "project=a/b: stderr" "$err" 'hcom-env: '
  assert_eq "project=a/b: stderr lines" "$(line_count "$work/err")" 1

  export ZMX_SESSION='bad/name.1'
  export ZMX_STUB_LABELS='project=nemesis id=1'
  run_env "$main_dir"
  assert_eq "identifier bad/name: exit" "$rc" 1
  assert_eq "identifier bad/name: stdout" "$out" ''
  assert_contains "identifier bad/name: stderr names the value" "$err" 'bad/name'
  assert_eq "identifier bad/name: stderr lines" "$(line_count "$work/err")" 1
}

# 11. Without --ensure nothing is created.
case_11() {
  export XDG_STATE_HOME="$work/state11"
  export ZMX_SESSION=nemesis-ide-013.2
  export ZMX_STUB_LABELS='project=nemesis id=2'
  run_env "$worktree_dir"
  assert_eq "exit" "$rc" 0
  assert_output "$work/state11/hcom/nemesis/.hcom" nemesis-ide-013
  assert_eq "stderr" "$err" ''
  if [ -e "$work/state11/hcom" ]; then
    die "created $work/state11/hcom without --ensure"
  fi
}

# 12. --ensure creates the mailbox: 0700 dirs and the zmux terminal, nothing else.
case_12() {
  export XDG_STATE_HOME="$work/state12"
  export ZMX_SESSION=nemesis-ide-013.2
  export ZMX_STUB_LABELS='project=nemesis id=2'
  local project_dir="$work/state12/hcom/nemesis"
  local hcom_dir="$project_dir/.hcom"
  run_env "$worktree_dir" --ensure
  assert_eq "exit" "$rc" 0
  assert_output "$hcom_dir" nemesis-ide-013
  assert_eq "stderr" "$err" ''
  assert_eq "project dir mode" "$(stat -c %a "$project_dir")" 700
  assert_eq ".hcom mode" "$(stat -c %a "$hcom_dir")" 700
  assert_eq "mailbox contents" "$(ls -A "$hcom_dir")" config.toml
  assert_files_eq "config.toml" "$hcom_dir/config.toml" "$mailbox_config"
}

# 13. --ensure keeps an existing config.toml.
case_13() {
  export ZMX_SESSION=nemesis-ide-013.2
  export ZMX_STUB_LABELS='project=nemesis id=2'
  local hcom_dir="$work/state13/hcom/nemesis/.hcom"
  local other_dir="$work/state13b/hcom/nemesis/.hcom"
  {
    printf '[x]\na = 1\n'
    cat "$mailbox_config"
  } >"$work/want13"

  export XDG_STATE_HOME="$work/state13"
  mkdir -p "$hcom_dir"
  printf '[x]\na = 1\n' >"$hcom_dir/config.toml"
  run_env "$worktree_dir" --ensure
  assert_eq "newline: exit" "$rc" 0
  assert_output "$hcom_dir" nemesis-ide-013
  assert_eq "newline: stderr" "$err" ''
  assert_files_eq "newline: config.toml" "$hcom_dir/config.toml" "$work/want13"
  assert_eq "newline: preset heading count" \
    "$(count_lines "$hcom_dir/config.toml" '[terminal.presets.zmux]')" 1

  cp "$hcom_dir/config.toml" "$work/before13"
  run_env "$worktree_dir" --ensure
  assert_eq "second --ensure: exit" "$rc" 0
  assert_files_eq "second --ensure: config.toml" "$hcom_dir/config.toml" "$work/before13"

  export XDG_STATE_HOME="$work/state13b"
  mkdir -p "$other_dir"
  printf '[x]\na = 1' >"$other_dir/config.toml"
  run_env "$worktree_dir" --ensure
  assert_eq "no final newline: exit" "$rc" 0
  assert_files_eq "no final newline: config.toml" "$other_dir/config.toml" "$work/want13"
  assert_eq "no final newline: preset heading count" \
    "$(count_lines "$other_dir/config.toml" '[terminal.presets.zmux]')" 1

  # The heading as an unterminated last line still counts as present.
  local last_dir="$work/state13c/hcom/nemesis/.hcom"
  export XDG_STATE_HOME="$work/state13c"
  mkdir -p "$last_dir"
  printf '[x]\na = 1\n[terminal.presets.zmux]' >"$last_dir/config.toml"
  {
    printf '[x]\na = 1\n[terminal.presets.zmux]\n'
    cat "$active"
  } >"$work/want13c"
  run_env "$worktree_dir" --ensure
  assert_eq "heading last, unterminated: exit" "$rc" 0
  assert_files_eq "heading last, unterminated: config.toml" "$last_dir/config.toml" "$work/want13c"
}

# 14. Two --ensure runs at once still write the preset once.
case_14() {
  export ZMX_SESSION=nemesis.1
  export ZMX_STUB_LABELS='project=nemesis id=1'
  {
    printf '[x]\na = 1\n'
    cat "$mailbox_config"
  } >"$work/want14"
  local round=0
  while [ "$round" -lt 20 ]; do
    round=$((round + 1))
    local state="$work/state14/$round"
    local hcom_dir="$state/hcom/nemesis/.hcom"
    export XDG_STATE_HOME="$state"
    mkdir -p "$hcom_dir"
    printf '[x]\na = 1\n' >"$hcom_dir/config.toml"
    (cd "$main_dir" && exec hcom-env --ensure) >"$work/c1" 2>"$work/c1err" &
    local first=$!
    (cd "$main_dir" && exec hcom-env --ensure) >"$work/c2" 2>"$work/c2err" &
    local second=$!
    if ! wait "$first"; then
      die "round $round: first --ensure failed: $(cat "$work/c1err")"
    fi
    if ! wait "$second"; then
      die "round $round: second --ensure failed: $(cat "$work/c2err")"
    fi
    assert_files_eq "round $round: config.toml" "$hcom_dir/config.toml" "$work/want14"
    local leftover=() path=''
    for path in "$hcom_dir"/config.toml.*; do
      if [ -e "$path" ]; then
        leftover+=("$path")
      fi
    done
    assert_eq "round $round: leftover temp files" "${#leftover[@]}" 0
  done
}

# 14b. --ensure waits for the project's lock (case 14 catches a missing lock
# only when the race lands): a holder keeps it for a second, and --ensure
# must not finish before the holder lets go.
case_14b() {
  export XDG_STATE_HOME="$work/state14b"
  export ZMX_SESSION=nemesis.1
  export ZMX_STUB_LABELS='project=nemesis id=1'
  local project_dir="$work/state14b/hcom/nemesis"
  mkdir -p "$project_dir"
  # shellcheck disable=SC2016 # the inner shell expands its own arguments
  flock "$project_dir/ensure.lock" sh -c ': >"$1"; sleep 1; : >"$2"' _ \
    "$work/held14b" "$work/released14b" &
  local holder=$!
  local tries=0
  while [ ! -e "$work/held14b" ]; do
    tries=$((tries + 1))
    if [ "$tries" -gt 100 ]; then
      die "the lock holder never took the lock"
    fi
    sleep 0.05
  done
  run_env "$main_dir" --ensure
  local released=0
  if [ -e "$work/released14b" ]; then
    released=1
  fi
  wait "$holder"
  assert_eq "exit" "$rc" 0
  assert_eq "--ensure finished after the holder let go" "$released" 1
  assert_files_eq "config.toml" "$project_dir/.hcom/config.toml" "$mailbox_config"
}

# 15. The scope check warns and never fails; there is none without --ensure.
case_15() {
  export XDG_STATE_HOME="$work/state15"
  export ZMX_SESSION=nemesis-ide-013.2
  export ZMX_STUB_LABELS='project=nemesis id=2'
  local hcom_dir="$work/state15/hcom/nemesis/.hcom"
  local warning
  warning='hcom-env: could not confirm a WM-independent scope for session nemesis-ide-013.2; its hcom channel may not survive a WM restart (a custom ZMX_LAUNCHER can cause this)'

  export HCOM_ENV_CGROUP="$work/cgroup-app"
  printf '0::/user.slice/user-%s.slice/user@%s.service/app.slice/app-niri.scope\n' \
    "$uid" "$uid" >"$HCOM_ENV_CGROUP"
  run_env "$worktree_dir" --ensure
  assert_eq "app scope: exit" "$rc" 0
  assert_output "$hcom_dir" nemesis-ide-013
  assert_eq "app scope: stderr" "$err" "$warning"

  export HCOM_ENV_CGROUP="$work/cgroup-system"
  printf '0::/system.slice/run-x.scope\n' >"$HCOM_ENV_CGROUP"
  run_env "$worktree_dir" --ensure
  assert_eq "system scope: exit" "$rc" 0
  assert_eq "system scope: stderr" "$err" "$warning"

  export HCOM_ENV_CGROUP="$work/cgroup-ok"
  run_env "$worktree_dir" --ensure
  assert_eq "confirmed: exit" "$rc" 0
  assert_eq "confirmed: stderr" "$err" ''

  export HCOM_ENV_CGROUP="$work/cgroup-app"
  run_env "$worktree_dir"
  assert_eq "no --ensure: exit" "$rc" 0
  assert_eq "no --ensure: stderr" "$err" ''
}

# 16. The CMD form exports the mailbox and execs the CMD untouched.
case_16() {
  export XDG_STATE_HOME="$work/state16"
  export ZMX_SESSION=nemesis-ide-013.2
  export ZMX_STUB_LABELS='project=nemesis id=2'
  local hcom_dir="$work/state16/hcom/nemesis/.hcom"

  run_env "$worktree_dir" --ensure -- env
  assert_eq "env: exit" "$rc" 0
  assert_eq "env: stderr" "$err" ''
  assert_has_line "env: HCOM_DIR" "$out" "HCOM_DIR=$hcom_dir"
  assert_has_line "env: HCOM_TAG" "$out" "HCOM_TAG=nemesis-ide-013"
  run_env "$worktree_dir" -- printf '%s|' 'a b' c
  assert_eq "args: exit" "$rc" 0
  assert_eq "args: stdout" "$out" 'a b|c|'
  assert_eq "args: stderr" "$err" ''
}

# 17. Usage errors: one line, exit 2, before anything is derived.
case_17() {
  export ZMX_SESSION=nemesis.1
  export ZMX_STUB_LABELS='project=nemesis id=1'

  run_env "$main_dir" --bogus
  assert_eq "--bogus: exit" "$rc" 2
  assert_eq "--bogus: stdout" "$out" ''
  assert_eq "--bogus: stderr lines" "$(line_count "$work/err")" 1
  assert_only_lines_with_prefix "--bogus: stderr" "$err" 'hcom-env: '

  run_env "$main_dir" --
  assert_eq "--: exit" "$rc" 2
  assert_eq "--: stdout" "$out" ''
  assert_eq "--: stderr lines" "$(line_count "$work/err")" 1
  assert_only_lines_with_prefix "--: stderr" "$err" 'hcom-env: '
}

# 18. terminal.active: --ensure sets it when unset, and never overrides it.
# hcom strips HCOM_TERMINAL from the tools it launches, so the config is the
# only way a peer an agent asks for opens through the preset.
ensure_config() { # ensure_config <name> <config.toml content>: --ensure on it
  local hcom_dir="$work/state18-$1/hcom/nemesis/.hcom"
  export XDG_STATE_HOME="$work/state18-$1"
  mkdir -p "$hcom_dir"
  printf '%s' "$2" >"$hcom_dir/config.toml"
  run_env "$main_dir" --ensure
  assert_eq "$1: exit" "$rc" 0
  assert_eq "$1: stderr" "$err" ''
  config="$hcom_dir/config.toml"
}

case_18() {
  export ZMX_SESSION=nemesis.1
  export ZMX_STUB_LABELS='project=nemesis id=1'
  local config=''

  # A mailbox from before: the preset, no active terminal.
  ensure_config preset-only "$(cat "$preset")"$'\n'
  cat "$preset" "$active" >"$work/want18a"
  assert_files_eq "preset-only: config.toml" "$config" "$work/want18a"
  run_env "$main_dir" --ensure
  assert_files_eq "preset-only, second --ensure: config.toml" "$config" "$work/want18a"

  # The user's choice stands, with or without the preset.
  local mine=$'[terminal]\nactive = "kitty"\n'
  ensure_config user-set "$mine$(cat "$preset")"$'\n'
  printf '%s' "$mine" | cat - "$preset" >"$work/want18b"
  assert_files_eq "user-set: config.toml" "$config" "$work/want18b"

  ensure_config user-set-no-preset "$mine"
  printf '%s' "$mine" | cat - "$preset" >"$work/want18c"
  assert_files_eq "user-set, no preset: config.toml" "$config" "$work/want18c"

  # A [terminal] table without active gets it there, not a second table.
  ensure_config table-only $'[ terminal ] # mine\nx = 1\n'
  {
    printf '[ terminal ] # mine\nactive = "zmux"\nx = 1\n'
    cat "$preset"
  } >"$work/want18d"
  assert_files_eq "table, no active: config.toml" "$config" "$work/want18d"

  # active under another table is not the terminal's.
  ensure_config other-table $'[x]\nactive = "kitty"\n'
  {
    printf '[x]\nactive = "kitty"\n'
    cat "$mailbox_config"
  } >"$work/want18e"
  assert_files_eq "active elsewhere: config.toml" "$config" "$work/want18e"
}

for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 14b 15 16 17 18; do
  run_case "$n"
done

printf 'hcom-env: all %s cases passed\n' "$cases"
