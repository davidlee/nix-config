#!/usr/bin/env bash
# hcom-env — name this session's hcom mailbox, and create it with --ensure.
#
# The mailbox is `<state>/hcom/<project>/.hcom` with tag `<identifier>`. The
# project is the directory's (zmx-new --identity), unless the session carries a
# `project` label: a session is where the work happens, so its label wins, with
# one line of complaint. The identifier is the session name up to its last dot,
# so `nemesis-ide-013.2` is the worktree `nemesis-ide-013`, in project nemesis.
#
# --ensure creates the mailbox under one lock, with the zmux terminal preset
# hcom opens harnesses through, then checks (DEC-016) that the session runs in
# a WM-independent scope: a WM restart must not take the channel with it.
#
# `@flock@` is substituted by hcom-env.nix. Nothing else is: the harness is
# exec'd with the caller's PATH, so the scripts add nothing to it.
set -euo pipefail

usage_error() { # usage_error <why>
  printf 'hcom-env: %s; usage: hcom-env [--ensure] [--enrol] [-- CMD...]\n' "$1" >&2
  exit 2
}

die() { # die <line>
  printf '%s\n' "$1" >&2
  exit 1
}

# --- arguments -------------------------------------------------------------

ensure=0
enrol=0
have_cmd=0
cmd=()
while [ $# -gt 0 ]; do
  case $1 in
    --ensure)
      ensure=1
      shift
      ;;
    --enrol)
      enrol=1
      shift
      ;;
    --)
      shift
      cmd=("$@")
      have_cmd=1
      break
      ;;
    *)
      usage_error "unknown argument: $1"
      ;;
  esac
done
if [ "$have_cmd" = 1 ] && [ ${#cmd[@]} -eq 0 ]; then
  usage_error 'no CMD after --'
fi
if [ "$enrol" = 1 ] && [ "$have_cmd" = 0 ]; then
  usage_error '--enrol needs a CMD after --'
fi

# --- derivation ------------------------------------------------------------

session=${ZMX_SESSION:-}
if [ -z "$session" ]; then
  die 'hcom-env: no zmx session (ZMX_SESSION unset); no mailbox'
fi

# Where the caller stands: project, and the identifier a bare shell has.
dir_project=''
dir_identifier=''
if ! identity=$(zmx-new --identity 2>/dev/null); then
  die "hcom-env: zmx-new --identity failed in $PWD; no mailbox"
fi
while IFS= read -r line; do
  case $line in
    project=*) dir_project=${line#project=} ;;
    identifier=*) dir_identifier=${line#identifier=} ;;
  esac
done <<<"$identity"

# The session's labels, if its daemon answers: `id=2 project=x state=working`.
labels=$(timeout 3 zmx get "$session" 2>/dev/null) || labels=''
label_project=''
label_seen=0
if [ -n "$labels" ]; then
  read -ra words <<<"$labels"
  for word in "${words[@]}"; do
    case $word in
      project=*)
        label_project=${word#project=}
        label_seen=1
        ;;
    esac
  done
fi

project=$dir_project
if [ "$label_seen" = 1 ]; then
  project=$label_project
fi

identifier=$dir_identifier
case $session in
  *.*) identifier=${session%.*} ;;
esac

# A token becomes a path component and a label value: refuse anything else
# before it is named in a message or a directory.
valid_token() { # valid_token <value>
  case $1 in
    '' | . | ..) return 1 ;;
    *[!a-zA-Z0-9._-]*) return 1 ;;
  esac
  return 0
}

if ! valid_token "$project"; then
  die "hcom-env: invalid project '$project': must match [a-zA-Z0-9._-] and not be . or .."
fi
if ! valid_token "$identifier"; then
  die "hcom-env: invalid identifier '$identifier': must match [a-zA-Z0-9._-] and not be . or .."
fi

if [ "$label_seen" = 1 ] && [ "$label_project" != "$dir_project" ]; then
  printf 'hcom-env: session %s is labelled project=%s, but this directory is project %s; using mailbox %s\n' \
    "$session" "$label_project" "$dir_project" "$label_project" >&2
fi

case "${XDG_STATE_HOME:-}" in
  *$'\n'*) die 'hcom-env: XDG_STATE_HOME contains a newline; no mailbox' ;;
esac
case "${HOME:-}" in
  *$'\n'*) die 'hcom-env: HOME contains a newline; no mailbox' ;;
esac

state=${XDG_STATE_HOME:-$HOME/.local/state}
PROJECT_DIR=$state/hcom/$project
HCOM_DIR=$PROJECT_DIR/.hcom
HCOM_TAG=$identifier

# --- --ensure --------------------------------------------------------------

preset_heading='[terminal.presets.zmux]'

has_preset() { # has_preset <config.toml>
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$line" = "$preset_heading" ]; then
      return 0
    fi
  done <"$1"
  return 1
}

write_preset() {
  local toml=$HCOM_DIR/config.toml tmp=''
  if [ -f "$toml" ] && has_preset "$toml"; then
    return
  fi
  tmp=$(mktemp "$HCOM_DIR/config.toml.XXXXXX")
  {
    if [ -f "$toml" ]; then
      # As it is, but ending in a newline the preset can follow.
      while IFS= read -r line || [ -n "$line" ]; do
        printf '%s\n' "$line"
      done <"$toml"
    fi
    printf '%s\n' "$preset_heading"
    printf '%s\n' 'binary = "zmx"'
    printf '%s\n' 'open = "zmx-new --detach bash {script}"'
    printf '%s\n' 'close = "zmx-new --close {id}"'
  } >"$tmp"
  mv "$tmp" "$toml"
}

ensure_mailbox() {
  # 0700 for what is created, in a subshell: the umask is not the CMD's.
  (umask 077 && mkdir -p "$PROJECT_DIR")
  exec 9>"$PROJECT_DIR/ensure.lock"
  # Bounded: a wedged holder must not keep the harness from starting.
  if ! @flock@ -w 10 9; then
    die "hcom-env: could not lock $PROJECT_DIR/ensure.lock in 10 s; no mailbox"
  fi
  (umask 077 && mkdir -p "$HCOM_DIR")
  [ -e "$HCOM_DIR/config.env" ] || : >"$HCOM_DIR/config.env"
  write_preset
  exec 9>&-
}

# --- scope check (DEC-016) -------------------------------------------------

in_wm_independent_scope() {
  local file=${HCOM_ENV_CGROUP:-/proc/self/cgroup} line path='' last=''
  if [ ! -r "$file" ]; then
    return 1
  fi
  while IFS= read -r line; do
    case $line in
      0::*) path=${line#0::} ;;
    esac
  done <"$file"
  case $path in
    *"/user@$UID.service/"*) ;;
    *) return 1 ;;
  esac
  last=${path##*/}
  case $last in
    run-*.scope) return 0 ;;
  esac
  return 1
}

if [ "$ensure" = 1 ]; then
  ensure_mailbox
  if ! in_wm_independent_scope; then
    printf 'hcom-env: could not confirm a WM-independent scope for session %s; its hcom channel may not survive a WM restart (a custom ZMX_LAUNCHER can cause this)\n' \
      "$session" >&2
  fi
fi

# --- output ----------------------------------------------------------------

if [ "$have_cmd" = 0 ]; then
  printf 'HCOM_DIR=%s\nHCOM_TAG=%s\n' "$HCOM_DIR" "$HCOM_TAG"
  exit 0
fi

export HCOM_DIR HCOM_TAG
# An ambient enrolment must not reach a CMD that did not ask for it.
if [ "$enrol" = 1 ]; then
  export JAIL_HCOM_ENROL=1
else
  unset JAIL_HCOM_ENROL
fi
exec "${cmd[@]}"
