# agents.postal: postal's broker, the agent mailbox, as a user service on the
# host's PostgreSQL (postal CHR-005, CHR-007), with a daily backup of its
# database (postal CHR-009). The launcher is in features/terminal.nix
# (overlays/postal.nix).
# Listed in ../agents.nix. Linux only: the broker reads /proc.
#
# Smoke:
#   systemctl --user status postal-broker
#   journalctl --user -u postal-broker -f
#   psql -U postal -d postal -c 'select count(*) from launches'
#   systemctl --user start postal-backup && ls ~/.local/state/postal-backup
{lib, ...}: {
  name = "postal";
  requires = ["services.postgresql"];
  platforms = lib.platforms.linux;

  # The broker's own role: no superuser, createdb or createrole, so a broker
  # bug reaches its own database only (postal RV-001 F-19). Other processes of
  # the user keep the user's superuser role. Peer authentication otherwise
  # admits only the role named for the account, so a map lets the account
  # connect as `postal`, to that database only. These lines come before the
  # module's own `local all all peer`, which it adds with mkAfter.
  nixos = {username, ...}: {
    services.postgresql = {
      ensureDatabases = ["postal"];
      ensureUsers = [
        {
          name = "postal";
          ensureDBOwnership = true;
        }
      ];
      identMap = "postal ${username} postal";
      authentication = "local postal postal peer map=postal";
    };
  };

  homeManager = {
    inputs,
    pkgs,
    ...
  }: let
    database = ["PGHOST=/run/postgresql" "PGUSER=postal" "PGDATABASE=postal"];
  in {
    systemd.user.services.postal-broker = {
      Unit.Description = "postal broker: the agent mailbox";
      Service = {
        ExecStart = "${inputs.postal.packages.${pkgs.stdenv.hostPlatform.system}.postal-broker}/bin/postal-broker";
        # Its runtime directory is $XDG_RUNTIME_DIR/postal. No
        # RuntimeDirectory=: jails mount directories below it, and systemd
        # would delete them when the broker stops.
        # doctrine-rv: a rally referee that reads a doctrine review ledger
        # (postal SL-008). It runs `doctrine` from the user manager's PATH
        # (~/.local/share/doctrine/bin).
        Environment =
          database
          ++ [
            "POSTAL_REFEREE_DOCTRINE_RV=${inputs.postal.packages.${pkgs.stdenv.hostPlatform.system}.postal-referee-doctrine-rv}/bin/postal-referee-doctrine-rv"
          ];
        # Exit 1 is every failure, the loss of the database among them, and
        # asks for a new start; 0 is a stop somebody asked for. A user unit
        # cannot order itself after the system's postgresql.service: until it
        # is up, the broker fails and starts again, every 5 s.
        Restart = "on-failure";
        RestartSec = 5;
        # SIGTERM finishes the change in progress, and waits for a hanging
        # database without a limit (postal RV-025 F-5).
        TimeoutStopSec = 15;
        # The log never waits, so long as nothing else writes to its output
        # (postal RV-025 F-9). The unit's journal stream is its own.
        StandardOutput = "journal";
        StandardError = "journal";
      };
      Install.WantedBy = ["default.target"];
    };

    # Each set is complete, so a restore needs one directory only. Restore:
    # postal's docs/install.md, "Backups".
    systemd.user.services.postal-backup = {
      Unit = {
        Description = "Back up postal's database";
        # A missed run is caught up at login, perhaps before PostgreSQL is up:
        # try 5 times, then stay failed until the next day.
        StartLimitIntervalSec = 600;
        StartLimitBurst = 5;
      };
      Service = {
        Type = "oneshot";
        ExecStart = "${lib.getExe (import ../services/pg-dump-set.nix pkgs)} %S/postal-backup";
        Environment = database;
        Restart = "on-failure";
        RestartSec = 30;
      };
    };

    systemd.user.timers.postal-backup = {
      Unit.Description = "Daily backup of postal's database";
      Timer = {
        OnCalendar = "*-*-* 03:00:00";
        Persistent = true;
      };
      Install.WantedBy = ["timers.target"];
    };
  };
}
