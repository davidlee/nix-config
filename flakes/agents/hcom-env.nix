# agents/hcom-env.nix — the `hcom-env` tool: which hcom mailbox this session
# uses, and `--ensure` to create it (zmux SL-001 PHASE-05).
#
# The script reasons for itself; this file only pins flock's store path. No
# runtimeInputs on purpose: the script execs a harness, and the harness must
# see the PATH it was launched with, not one we built.
{
  writeShellApplication,
  util-linux,
}:
writeShellApplication {
  name = "hcom-env";
  text =
    builtins.replaceStrings
    ["@flock@"]
    ["${util-linux}/bin/flock"]
    (builtins.readFile ./hcom-env.sh);
}
