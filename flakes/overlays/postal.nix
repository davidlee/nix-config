# postal's launcher (postal-launch, postal-run) for host homes. postal builds
# it for Linux only but exports dev-tools for darwin too, so the guard tests
# the package itself: a test of the system alone would pass on darwin and
# expose an attribute that throws when forced (postal SL-004, RV-026 F-2).
# A function of system for the reason overlays/agents.nix gives.
{inputs}: system: _: _:
inputs.nixpkgs.lib.optionalAttrs ((inputs.postal.packages.${system} or {}) ? postal-launcher) {
  inherit (inputs.postal.packages.${system}) postal-launcher;
}
