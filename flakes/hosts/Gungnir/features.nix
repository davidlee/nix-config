# Gungnir's feature selection: Sleipnir's profiles, without games, creative
# apps, and anything bound to Sleipnir's hardware or home LAN. Anything not
# named here is off (tree features default to false).
{
  imports = [
    ../../features/profiles/workstation.nix
    ../../features/profiles/personal-linux.nix
  ];

  # A guest has no RTC wake (workstation default).
  feature.session.snooze.enable = false;

  # No aarch64-linux outputs: satan-attrd and goad (EVD-007). The system
  # half of satan evaluates; the home half does not, so the whole area is off.
  # Each line but runner is needed to evaluate; runner evaluates but needs the
  # capsule room, which a guest lacks (virt.capsule off).
  feature.satan = {
    harness.enable = false;
    attrd.enable = false;
    runner.enable = false;
    malebolge.enable = false;
    postgres-backup.enable = false;
    screwtape.enable = false;
  };
  feature.attention.goad.enable = false;

  # Unused here, and its Flutter build (cache-missing override, ISS-028)
  # OOM-killed the install in a 12 GB guest (SL-025 PHASE-04).
  feature.services.rustdesk.enable = false;

  feature.services.postgresql.enable = true;
  feature.media.obs.enable = true;
  feature.editor = {
    zed.enable = true;
    lem.enable = true;
  };
  feature.notes.joplin.enable = true;
  feature.ai.claude-desktop.enable = true;

  feature.desktop.greeter.enable = true; # default session in config.nix
  feature.desktop-shell = {
    noctalia.enable = true;
    walker.enable = true;
  };
  feature.compositor = {
    river.enable = true; # orrery's river: the default session
    sway.enable = true; # the cheap fallback
  };
}
