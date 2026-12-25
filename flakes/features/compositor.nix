# Compositors, in projection order (DEC-026). Shape: README § Feature tree.
# Each runs on the shared Wayland stack, so each requires desktop.core;
# ewm also requires editor.emacs, whose Emacs it runs.
_: [
  (import ./compositor/sway.nix)

  {
    name = "niri";
    requires = ["desktop.core"];
    nixos = _: {
      programs = {
        niri = {
          enable = true;
          useNautilus = true;
        };
      };
    };
    homeManager = {pkgs, ...}: {
      home.packages = with pkgs; [nirius];
    };
  }

  {
    name = "cosmic";
    requires = ["desktop.core"];
    nixos = _: {
      services = {
        desktopManager.cosmic.enable = true;
      };

      programs.firefox.preferences = {
        # disable libadwaita theming for Firefox
        "widget.gtk.libadwaita-colors.enabled" = false;
      };
      environment.sessionVariables = {COSMIC_DATA_CONTROL_ENABLED = 1;};
    };
  }

  {
    name = "kde";
    requires = ["desktop.core"];
    nixos = {pkgs, ...}: {
      # services = {
      #   xserver.enable = true;
      #
      #   displayManager.sddm = {
      #     enable = true;
      #     wayland.enable = true;
      #     settings.General.DisplayServer = "wayland";
      #   };
      #
      #   desktopManager.plasma6.enable = true;
      # };

      # programs.ssh.askPassword = pkgs.lib.mkForce "${pkgs.kdePackages.ksshaskpass.out}/bin/ksshaskpass";

      environment.systemPackages = with pkgs.kdePackages; [
        # kdeplasma-addons
        plasma-desktop

        pkgs.qt6Packages.qt6ct
        # plasma-systemmonitor
        # plasma-browser-integration
        # plasma-thunderbolt
        # plasma-vault
        plasma-workspace
        # plasma-workspace-wallpapers

        breeze
        breeze-icons
        breeze-gtk
        breeze-plymouth

        ksshaskpass
        kpkpass
        # kauth
        # kwallet-pam
        # kwalletmanager

        kiconthemes
        # kscreenlocker
        kwindowsystem
        kaccounts-providers

        kde-cli-tools
        # calendarsupport
        bluedevil
        bluez-qt
        # xwaylandvideobridge

        dolphin
        dolphin-plugins
        drkonqi

        #kate
        # kweather
        # gwenview
        # karchive
        # marknote
      ];

      # environment.plasma6.excludePackages = with pkgs.kdePackages; [
      #   plasma-browser-integration
      # ];
    };
  }

  {
    name = "mango";
    requires = ["desktop.core"];
    nixos = {inputs, ...}: {
      imports = [inputs.mangowm.nixosModules.mango];
      programs.mango.enable = true;
    };
  }

  # river ≥0.4: compositor only; windows are placed by a separate window
  # manager speaking river-window-management-v1 (protocol XML under
  # share/river-protocols). Not programs.river: that aliases river-classic.
  # The session runs ~/.config/river/init, which starts the WM.
  #
  # river-session.target makes that session systemd's graphical session, as
  # umbriel-session.target does for umbriel. The greeter launches river, not
  # systemd, so the init script starts the target and stops it when river
  # sends it SIGTERM on exit (IMP-077).
  #
  # river is orrery's (an untagged main): orrery publishes its contexts over
  # river-workspace-v1, which 0.5.2 lacks; river re-exports them as
  # ext-workspace-v1 for Noctalia's bar. orrery's flake holds the one pin, so
  # the compositor and orrery's protocol bindings (~/.config/river/init:
  # devEnv's WAYLAND_PROTOCOL_DIRS) come from the same river. A re-pin there
  # reaches the session at the next lock of the orrery input.
  {
    name = "river";
    requires = ["desktop.core"];
    nixos = {
      inputs,
      pkgs,
      ...
    }: let
      inherit (inputs.orrery.packages.${pkgs.stdenv.hostPlatform.system}) river;
    in {
      environment.systemPackages = [river];
      services.displayManager.sessionPackages = [river];
    };
    homeManager = {
      inputs,
      pkgs,
      ...
    }: {
      # `orrery`, the client for orrery's control socket (orrery SL-011):
      # pickers pipe through it, e.g. `orrery contexts | noctalia dmenu |
      # orrery switch-context -`. river init exports ORRERY_SOCKET.
      #
      # `orrery-project-for`, which names the declared project that holds a
      # directory (orrery ISS-081). `zmx-new` and postal's launcher look for
      # it on PATH, so that the three programs give a repository one project;
      # without it each derives its own. It carries sbcl.
      home.packages = with inputs.orrery.packages.${pkgs.stdenv.hostPlatform.system}; [
        orrery-cli
        orrery-project-for
      ];
      systemd.user.targets.river-session.Unit = {
        Description = "River compositor session";
        Documentation = ["man:systemd.special(7)"];
        BindsTo = ["graphical-session.target"];
        Wants = ["graphical-session.target" "xdg-desktop-autostart.target"];
        After = ["graphical-session-pre.target"];
        Before = ["xdg-desktop-autostart.target"];
      };
    };
  }

  # A window manager for river, not a compositor: river's session runs
  # ~/.config/river/init, which starts it; nested, `river -c argen`.
  # Configured at runtime by ~/.config/argen/init through argenctl.
  {
    name = "argen";
    requires = ["compositor.river"];
    nixos = {
      inputs,
      pkgs,
      ...
    }: {
      environment.systemPackages = [inputs.argen.packages.${pkgs.stdenv.hostPlatform.system}.default];
    };
  }

  {
    name = "umbriel";
    requires = ["desktop.core"];
    nixos = {inputs, ...}: {
      imports = [inputs.umbriel.nixosModules.default];
      programs.umbriel.enable = true;
      # there's also a HM module
    };
  }

  # Emacs as the compositor: a second greeter session beside umbriel. It runs
  # flakes/emacs's build with EWM, not the module's bare emacs-pgtk, so the
  # config finds its packages; editor.emacs runs the same build (IMP-076).
  # That daemon owns the default server socket; editor.emacs's unit skips
  # this session.
  {
    name = "ewm";
    requires = ["desktop.core" "editor.emacs"];
    nixos = {
      inputs,
      pkgs,
      ...
    }: {
      imports = [inputs.ewm.nixosModules.default];
      programs.ewm = {
        enable = true;
        emacsPackage = inputs.emacs.packages.${pkgs.stdenv.hostPlatform.system}.emacs-ewm;
      };
    };
    homeManager = {
      inputs,
      pkgs,
      ...
    }: let
      foxmacs = inputs.foxmacs.packages.${pkgs.stdenv.hostPlatform.system};
      # globalExtensions installs by addonId, which foxmacs' packages lack.
      withAddonId = addonId: pkg:
        pkg.overrideAttrs (old: {passthru = (old.passthru or {}) // {inherit addonId;};});
    in {
      emacsPackage = inputs.emacs.packages.${pkgs.stdenv.hostPlatform.system}.emacs-ewm;
      # foxmacs (Firefox control from Emacs) works only under EWM. Needs the
      # Firefox in web.nix, which accepts the unsigned extension.
      programs.firefox = {
        nativeMessagingHosts = [foxmacs.foxmacs-host];
        globalExtensions = [(withAddonId "foxmacs@blad.is" foxmacs.foxmacs-extension)];
      };
    };
  }
]
