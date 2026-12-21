# pg-dump-set as a package, for each feature that backs up a database
# (satan.postgres-backup, agents.postal). Not a feature itself.
# Tests: ./pg-dump-set-test (checks.<system>.pg-dump-set).
pkgs:
pkgs.writeShellApplication {
  name = "pg-dump-set";
  # pg_dump refuses a server newer than itself: at least services.postgresql's.
  runtimeInputs = [pkgs.coreutils pkgs.findutils pkgs.postgresql_18];
  text = builtins.readFile ./pg-dump-set;
}
