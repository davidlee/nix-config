# agents/zmx-state-relay.nix — a jailed harness advertises `state` on the host
# zmx session it was launched in (IMP-070).
#
#   host                                        jail
#   launcher ($ZMX_SESSION: the session)
#    ├─ zmx-state-jail-listener DIR  ◄── DIR/socket, read-only ── /run/zmx-state/state.sock
#    │    per connection, one line:                                  ▲
#    │      working | blocked -> the host's zmx-state                │
#    │      reply: what it prints                   `zmx-state VALUE`: socat ─┘
#    └─ exec bwrap
#
# A session's own socket is a whole client: a jail holding it could `zmx send`.
# This one writes one label, with the two values a harness owns (`done` and
# `failed` are a dispatcher's), on a session the jail never names. The reply is
# that session's labels, which are claims, not secrets (zmux VOCABULARY.md).
#
# The host's zmx-state does the writing, found on the launching PATH with the
# host's zmx: the session's daemon is the host's, and zmx's socket is an unstable
# ABI. So the rule is zmux's alone, and what it writes beside the label comes
# with it: the session's project and state on each orrery window that shows it
# (zmux IMP-022). Those windows are found on the host from the session's name,
# so no pid of the jail's is needed (orrery RFC-013, question 8).
# No session or no host zmx-state: the jail launches without the relay, and
# `zmx-state` does nothing, as it does outside a session on the host.
#
# The hooks a jail's settings name: `harness` is zmux's harness/, which a jail has
# no checkout of. On PATH, as a persisted home outlives any store path.
{
  pkgs,
  combinators,
  harness,
}: let
  jailDir = "/run/zmx-state";
  socket = "state.sock";
  coreutils = "${pkgs.coreutils}/bin";
  # A hung session is bounded here, with the window writes zmx-state bounds
  # itself. Codex's three-second hook limit can still end the hook first, which
  # costs a title and leaves the listener to finish.
  stateTimeout = "${coreutils}/timeout 3";

  # One connection, on stdin and stdout. The value is checked here too, so that
  # nothing of the jail's reaches a command line unread. `zmx-state` gets no
  # stdin of the jail's, and its complaints stay off the terminal the launcher
  # shares with the harness. ZMX_SESSION is the launcher's.
  handler = pkgs.writeShellScript "zmx-state-jail-handler" ''
    exec 2> /dev/null
    IFS= read -r -t 1 -n 16 value || exit 0
    case $value in working | blocked) ;; *) exit 0 ;; esac
    exec ${stateTimeout} zmx-state "$value" < /dev/null
  '';

  relay = import ./launch-relay.nix {inherit pkgs;} {
    name = "zmx-state";
    inherit jailDir socket handler;
  };

  # The jail's `zmx-state`: the host's name and contract, so a harness doesn't
  # know it is jailed.
  client = pkgs.writeTextFile {
    name = "zmx-state-jail-client";
    destination = "/bin/zmx-state";
    executable = true;
    text = ''
      #!${pkgs.runtimeShell}
      [ -S ${jailDir}/${socket} ] || exit 0
      printf '%s\n' "$1" | ${coreutils}/timeout 5 ${pkgs.socat}/bin/socat -t 4 - UNIX-CONNECT:${jailDir}/${socket}
    '';
  };

  # A link, so the hook's `readlink -f` finds advertise.sh beside its parent.
  hooks = pkgs.runCommand "zmx-state-jail-hooks" {} ''
    mkdir -p "$out/bin"
    for name in claude codex; do
      test -x ${harness}/$name/zmx-state.sh
      ln -s ${harness}/$name/zmx-state.sh "$out/bin/zmx-state-$name"
    done
  '';

  # Runtime args, off the bwrap line (IMP-052). The listener inherits
  # ZMX_SESSION and PATH from the launcher.
  options = with combinators; [
    (add-runtime ''
      if [ -n "''${ZMX_SESSION:-}" ] && command -v zmx-state > /dev/null; then
        ${relay.launch ""}
      fi
    '')
    (add-pkg-deps [client hooks])
  ];
in {
  inherit options client hooks jailDir;
  inherit (relay) listener;
}
