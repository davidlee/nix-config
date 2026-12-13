# agents/hcom-run.nix — the `hcom-run` tool: run a tool under hcom, in this
# session's mailbox (zmux SL-001 PHASE-05).
#
# hcom is a package argument, not a runtimeInput, so the fake hcom that
# hcom-tools-test.nix supplies is what gets run, and so the script adds
# nothing to the PATH of the tool it execs.
{
  writeShellApplication,
  hcom,
  hcom-env,
}:
writeShellApplication {
  name = "hcom-run";
  text =
    builtins.replaceStrings
    ["@hcom@" "@hcom_env@"]
    ["${hcom}/bin/hcom" "${hcom-env}/bin/hcom-env"]
    (builtins.readFile ./hcom-run.sh);
}
