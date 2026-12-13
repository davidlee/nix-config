# The flake checks for hcom-env and hcom-run (zmux SL-001 PHASE-05): the
# behaviour test scripts, run against the packaged scripts.
#
# hcom-run is built here, not taken from packages, because what it execs must
# be a fake hcom: one that writes its argv and the hcom environment it was
# given, so a test can tell wrapping from not wrapping.
{
  pkgs,
  zmx-new,
  hcom-env,
}: let
  fakeHcom = pkgs.writeShellScriptBin "hcom" ''
    set -u
    for arg in "$@"; do
      printf '%s\n' "$arg" >>"''${FAKE_HCOM_LOG:?}"
    done
    printf 'env:HCOM_DIR=%s\n' "''${HCOM_DIR-}" >>"''${FAKE_HCOM_LOG}"
    printf 'env:HCOM_TAG=%s\n' "''${HCOM_TAG-}" >>"''${FAKE_HCOM_LOG}"
    printf 'env:HCOM_TERMINAL=%s\n' "''${HCOM_TERMINAL-}" >>"''${FAKE_HCOM_LOG}"
    # Only when set, so the cases that never set it expect nothing extra.
    if [ -n "''${JAIL_HCOM_ENROL+x}" ]; then
      printf 'env:JAIL_HCOM_ENROL=%s\n' "$JAIL_HCOM_ENROL" >>"''${FAKE_HCOM_LOG}"
    fi
  '';
  hcom-run = pkgs.callPackage ./hcom-run.nix {
    hcom = fakeHcom;
    inherit hcom-env;
  };
  run = name: test:
    pkgs.runCommand "${name}-tests" {
      nativeBuildInputs = [hcom-env hcom-run zmx-new pkgs.git pkgs.util-linux pkgs.coreutils];
    } ''
      bash ${test}
      touch "$out"
    '';
in {
  hcom-env = run "hcom-env" ./hcom-env.test.sh;
  hcom-run = run "hcom-run" ./hcom-run.test.sh;
}
