{username, ...}: {
  ## Env
  environment = {
    # globals set on init
    variables = {
      XCURSOR_SIZE = 24;
      ELECTRON_OZONE_PLATFORM_HINT = "auto";
      NIXOS_OZONE_WL = "1"; # a string: equal to the sessionVariables copy ewm sets
      MOZ_ENABLE_WAYLAND = 1;
      GTK_USE_PORTAL = 1;

      ## try for zoom:
      XDG_SESSION_TYPE = "wayland";
      # No XDG_CURRENT_DESKTOP / XDG_SESSION_DESKTOP: the launched session
      # sets its own identity (CPT-001). A global value leaks into processes
      # and misdirects portal config lookup.
      SDL_VIDEODRIVER = "wayland";
    };

    # initialized through PAM
    sessionVariables = {
      # HYPRCURSOR_SIZE = "24";
      XDG_SCREENSHOTS_DIR = "/home/${username}/Pictures/Screenshots";
    };
  };
}
