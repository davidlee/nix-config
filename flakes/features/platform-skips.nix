# Packages the cli features skip on a platform although their metadata says
# they are available there (DEC-036). Keyed by system; entries are package
# names, compared with lib.getName, so this file stays plain data. Applied by
# ./available.nix.
#
# aarch64-darwin:
# - watchman pulls the folly/fbthrift C++ tower, which fails to build.
# - gtt: depends on alsa-lib, not available on darwin.
# - udiskie: depends on libappindicator-gtk3, not available on darwin.
# - micro (listed as micro-with-wl-clipboard; getName gives pname): depends on wayland, not available on darwin.
# - fsearch: meta.broken, which availableOn ignores.
# - shell_cmds (killall) and yEd: not in cache.nixos.org; the user chose to
#   skip them rather than build locally (SL-008 PHASE-07 VH-1). Transient:
#   probes `killall` and `yed` (manual) in workarounds/default.nix (CHR-016).
# - binutils (binutils-wrapper): its cctools tools (ar, nm, strip, strings, …)
#   collide with gcc-wrapper's at equal priority, and gcc-wrapper already
#   ships them on darwin.
# gtt, udiskie, micro and fsearch fail to evaluate; availableOn sees only a package's own
# meta.platforms, not its dependencies (SL-008 PHASE-07, EX-1 extension).
#
# aarch64-linux (Gungnir, SL-025):
# - wl-clicker: meta.broken on aarch64-linux only, which availableOn ignores
#   (DEC-132). Probe `wl-clicker` (manual) in workarounds/default.nix (CHR-037).
{
  aarch64-darwin = ["watchman" "gtt" "udiskie" "micro" "fsearch" "shell_cmds" "yEd" "binutils-wrapper"];
  aarch64-linux = ["wl-clicker"];
}
