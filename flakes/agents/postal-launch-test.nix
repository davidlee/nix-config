# Postal launch (postal-launch.nix): which jails register, what a launch adds
# to the bwrap line, and that every outcome still starts the jail. The jails
# come from the production makers, so the test fails if the wiring is missing
# (postal SL-004 RV-026 F-3).
{
  pkgs,
  jail-nix,
}: let
  inherit (import ./test-fixtures.nix {inherit pkgs jail-nix;}) fakeBwrapAgents;
  agents = fakeBwrapAgents;

  # The jails that register, each with the harness it registers as, and the
  # jails that must not call postal-launch.
  registering = {
    claude = {
      jail = agents.makeJailedClaude {};
      harness = "claude";
    };
    codex = {
      jail = agents.makeJailedCodex {};
      harness = "codex";
    };
    pi = {
      jail = agents.makeJailedPi {};
      harness = "pi";
    };
    pi-research = {
      jail = agents.makeJailedPi {name = "pi-research";};
      harness = "pi";
    };
  };
  off = {
    shell = agents.makeJailedAgent {
      name = "shell";
      agent = pkgs.zsh;
    };
    pi-null = agents.makeJailedPi {
      name = "pi-null";
      postalHarness = null;
    };
    pi-isolated = agents.makeJailedPi {
      name = "pi-isolated";
      hostIntegrations = false;
    };
    eca = agents.makeJailedEca {};
  };
  launcher = name: jail: "${jail}/bin/jailed-${name}";
  lines = f: set: pkgs.lib.concatStringsSep "\n" (pkgs.lib.mapAttrsToList f set);

  # The host's postal-launch: logs its arguments, then acts as STUB_MODE says.
  stub = pkgs.writeShellScriptBin "postal-launch" ''
    echo "$*" >> "$POSTAL_LOG"
    keys() {
      echo POSTAL_SOCKET=/run/postal/postal.sock
      echo POSTAL_RUN=run-1
      echo "POSTAL_LAUNCH_DIR=$1"
    }
    case $STUB_MODE in
      ok) keys "$STUB_DIR"; echo POSTAL_LATER=ignored ;;
      fail) echo 'postal-launch: stub failure' >&2; exit 1 ;;
      decline) exit 1 ;; # outside zmx: silent
      incomplete) echo POSTAL_SOCKET=/run/postal/postal.sock; echo "POSTAL_LAUNCH_DIR=$STUB_DIR" ;;
      nodir) keys "$STUB_DIR/gone" ;;
    esac
  '';
in
  pkgs.runCommand "postal-launch-tests" {
    nativeBuildInputs = with pkgs; [gnugrep gawk coreutils];
  } ''
    refute() {
      if "$@"; then
        echo "refute: holds, expected not to: $*" >&2
        exit 1
      fi
    }
    t=$TMPDIR/postal
    mkdir -p "$t/run" "$t/project" "$t/launch"
    argv=$t/project/bwrap-argv
    err=$t/err
    log=$t/postal.log

    # Runs a jail's launcher with a fresh log; the env words follow the launcher.
    launch() {
      jail=$1
      shift
      rm -f "$argv"
      : > "$log"
      (cd "$t/project" && env -i LANG=C.UTF-8 HOME="$t" XDG_RUNTIME_DIR="$t/run" \
        POSTAL_LOG="$log" STUB_DIR="$t/launch" "$@" "$jail") 2> "$err"
      [ -s "$argv" ] || { echo "jail did not start: $jail" >&2; cat "$err" >&2; exit 1; }
    }
    warnings() { [ "$(grep -c '^postal: ' "$err" || true)" -eq "$1" ]; }
    # Three consecutive words on the bwrap line.
    has_seq() {
      awk -v a="$1" -v b="$2" -v c="$3" \
        'p2 == a && p1 == b && $0 == c { f = 1 } { p2 = p1; p1 = $0 } END { exit !f }' "$argv"
    }
    no_postal_args() {
      refute grep -Fq -- /run/postal "$argv"
      refute grep -Fxq -- POSTAL_SOCKET "$argv"
      refute grep -Fxq -- POSTAL_RUN "$argv"
    }
    with_stub="PATH=${stub}/bin"
    no_stub=PATH=/nonexistent

    # Route: each production maker, with no postalHarness argument, calls
    # postal-launch once with its harness name, and a result reaches bwrap:
    # the launch's directory read-only, and both variables. Unknown keys are
    # ignored, and nothing warns.
    check_registers() {
      launch "$1" "$with_stub" ZMX_SESSION=p.1 STUB_MODE=ok
      [ "$(cat "$log")" = "$2 --jail-path /run/postal" ] || { echo "$1: calls: $(cat "$log")" >&2; exit 1; }
      has_seq --ro-bind-try "$t/launch" /run/postal
      has_seq --setenv POSTAL_SOCKET /run/postal/postal.sock
      has_seq --setenv POSTAL_RUN run-1
      refute grep -Fq -- POSTAL_LATER "$argv"
      warnings 0
    }
    ${lines (name: r: "check_registers ${launcher name r.jail} ${r.harness}") registering}

    claude=${launcher "claude" registering.claude.jail}

    # Failure: postal-launch's own line, no warning of ours, no postal arguments.
    launch "$claude" "$with_stub" ZMX_SESSION=p.1 STUB_MODE=fail
    grep -Fxq 'postal-launch: stub failure' "$err"
    warnings 0
    no_postal_args

    # Missing, inside zmx and outside: one warning, no postal arguments.
    for session in ZMX_SESSION=p.1 NO_SESSION=1; do
      launch "$claude" "$no_stub" "$session"
      warnings 1
      grep -Fxq 'postal: postal-launch not found; no messaging' "$err"
      no_postal_args
    done

    # Present, outside zmx: called, declines silently.
    launch "$claude" "$with_stub" STUB_MODE=decline
    [ "$(cat "$log")" = "claude --jail-path /run/postal" ]
    warnings 0
    no_postal_args

    # A broken result on exit 0: one warning each, no postal arguments.
    launch "$claude" "$with_stub" ZMX_SESSION=p.1 STUB_MODE=incomplete
    warnings 1
    grep -Fxq 'postal: postal-launch gave no complete result; no messaging' "$err"
    no_postal_args
    launch "$claude" "$with_stub" ZMX_SESSION=p.1 STUB_MODE=nodir
    warnings 1
    grep -Fxq "postal: launch directory $t/launch/gone is missing; no messaging" "$err"
    no_postal_args

    # Off: no call and no warning, with postal-launch present and with it missing.
    check_off() {
      launch "$1" "$with_stub" ZMX_SESSION=p.1 STUB_MODE=ok
      [ ! -s "$log" ] || { echo "$1: called: $(cat "$log")" >&2; exit 1; }
      warnings 0
      no_postal_args
      launch "$1" "$no_stub" ZMX_SESSION=p.1
      warnings 0
      no_postal_args
    }
    ${lines (name: jail: "check_off ${launcher name jail}") off}

    # Node: postal's adapters are node scripts, so every jail that starts a
    # launch has node on its PATH (postal CHR-010). The shell and eca jails
    # start none and get no node from postal.
    node_path='--setenv PATH [^ ]*-nodejs-24[^ /]*/bin'
    has_node() {
      launch "$1" "$no_stub" NO_SESSION=1
      tr '\n' ' ' < "$argv" | grep -q -- "$node_path"
    }
    ${lines (name: r: "has_node ${launcher name r.jail}") registering}
    refute has_node ${launcher "shell" off.shell}
    refute has_node ${launcher "eca" off.eca}

    touch "$out"
  ''
